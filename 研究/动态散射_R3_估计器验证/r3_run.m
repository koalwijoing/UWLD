function r3_run(worker, design, frames)
if nargin<2, design="r3"; end
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
stage6=fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
r2=fullfile(research,'阶段六第二轮_20261130');
dep=fullfile(research,'动态散射估计器与应用验收_20261129');
series=fullfile(research,'阶段四配对功率矩独立验收_20261130');
short=fullfile(research,'动态散射阶段四短序列_20261129');
addpath(root,dep,series,stage6,r2);
cfg=jsondecode(fileread(fullfile(stage6,'冻结协议.json')));
p=u4_setup(dep);
p.packets=cfg.parents_per_group;
p.wave_seed=cfg.wave_seeds(worker);
p.frames=max(cfg.frames);
p.fps=25;
if nargin<3, frames=cfg.frames; end
cfg.frames=frames(:);
dx=p.window_m/p.grid;
nodes=((0:p.grid-1)-p.grid/2)*dx;
edges=[nodes-dx/2,nodes(end)+dx/2];
radii=[p.main_radius_m,p.comparison_radius_m];
weight={uwld_disk_cells(nodes,edges,dx,radii(1),[0,0]),uwld_disk_cells(nodes,edges,dx,radii(2),[0,0])};
tag=r3_cache_tag(stage6,root);
fprintf('CACHE_TAG %s\n',tag);
u7_wave_selected(p,[],@shot,cfg.frames(:).');

    function shot(frame,t,W,phase)
        q=p; q.packets=cfg.parents_per_group;
        M=ds_medium(q,phase,cfg.steps);
        M.profile=1; M.grid_half=M.half; M.use_mex=true;
        F=W*exp(-(p.absorption+p.scattering)*p.distance_m);
        Q=(F+circshift(F,-1,2))/2;
        B=(Q+circshift(Q,-1,1))/2;
        x=nodes+dx/2;
        ball=[sum(B,'all'),sum(F(weight{1}.index).*weight{1}.weight),sum(F(weight{2}.index).*weight{2}.weight)];
        if frame<=20
            archived=fullfile(short,'原始帧',sprintf('wave%d_frame%03d.mat',p.wave_seed,frame));
        else
            archived=fullfile(series,'100帧独立扩展','原始',sprintf('main_%d_%03d.mat',p.wave_seed,frame));
        end
        prior=load(archived,'B');
        err=max(abs(prior.B.map_w-B),[],'all');
        assert(err<1e-18 && max(abs(prior.B.aperture_w-ball))<1e-18);
        path=fullfile(root,'原始',sprintf('wave_%d_%03d.mat',p.wave_seed,frame));
        if ~isfile(path)
            solar=struct('x_m',x,'B_w',B,'ball_w',ball,'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'p',p,'previous_max_error_w',err);
            atomic(path,solar);
        end
        for seed=cfg.mc_seeds(:).'
                name=sprintf('%s_%s_%d_%03d_%d.mat',design,tag,p.wave_seed,frame,seed);
                out=fullfile(root,'原始',name);
                if isfile(out), continue; end
                t0=cputime;
                r=run(q,M,seed,t,design);
                cpu=cputime-t0;
                slim=struct('events',r.events,'history',r.collision_history,'map_w',r.map_w, ...
                    'score_w',r.score_w(:,1:3),'closure_rel',r.closure_rel,'cpu_s',cpu, ...
                    'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'mc_seed',seed,'design',char(design));
                atomic(out,slim);
                fprintf('Frame %d wave %d design %s MC %d: %d detected contributions (%.2f CPU s)\n', ...
                    frame,p.wave_seed,design,seed,size(r.events,1),cpu);
            end
    end

    function out=run(q,M,seed,t,design)
        out=r3_trace(q,[],seed,cfg.steps,true,medium=M,method="hybrid",time_s=t, ...
            proposal="legacy",terminal_depth_m=cfg.terminal_m,cone_directions=cfg.base_K,detail=false,outer_mix=0.35);
    end

end

function atomic(path,s)
tmp=[path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end
