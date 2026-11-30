function p6_run(worker)
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
dep=fullfile(research,'动态散射估计器与应用验收_20261129');
series=fullfile(research,'阶段四配对功率矩独立验收_20261130');
short=fullfile(research,'动态散射阶段四短序列_20261129');
addpath(root,dep,series);
cfg=jsondecode(fileread(fullfile(root,'冻结协议.json')));
p=u4_setup(dep);
p.packets=cfg.parents_per_group;
p.wave_seed=cfg.wave_seeds(worker);
p.frames=max(cfg.frames);
p.fps=25;
dx=p.window_m/p.grid;
nodes=((0:p.grid-1)-p.grid/2)*dx;
edges=[nodes-dx/2,nodes(end)+dx/2];
radii=[p.main_radius_m,p.comparison_radius_m];
weight={uwld_disk_cells(nodes,edges,dx,radii(1),[0,0]),uwld_disk_cells(nodes,edges,dx,radii(2),[0,0])};
if worker==1, limits(); end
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
        designs="legacy";
        if worker==1, designs=["legacy","region"]; end
        path=fullfile(root,'原始',sprintf('wave_%d_%03d.mat',p.wave_seed,frame));
        if ~isfile(path)
            solar=struct('x_m',x,'B_w',B,'ball_w',ball,'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'p',p,'previous_max_error_w',err);
            atomic(path,solar);
        end
        for design=designs
            for seed=cfg.mc_seeds(:).'
                name=sprintf('%s_%d_%03d_%d.mat',design,p.wave_seed,frame,seed);
                out=fullfile(root,'原始',name);
                if isfile(out), continue; end
                t0=cputime;
                r=run(q,M,seed,t,design);
                cpu=cputime-t0;
                check_scores(r,q);
                slim=struct('events',r.events,'history',r.collision_history,'map_w',r.map_w, ...
                    'score_w',r.score_w(:,1:3),'closure_rel',r.closure_rel,'cpu_s',cpu, ...
                    'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'mc_seed',seed,'design',char(design));
                atomic(out,slim);
                fprintf('Frame %d wave %d design %s MC %d: %d detected contributions (%.2f CPU s)\n', ...
                    frame,p.wave_seed,design,seed,size(r.events,1),cpu);
                if worker==1 && frame==1 && seed==cfg.mc_seeds(1) && design=="legacy"
                    fine=M; fine.hmax=M.hmax/2;
                    d=run(q,fine,seed,t,"legacy"); check_scores(d,q);
                    atomic(fullfile(root,'原始','加密步长对照.mat'),struct('events',d.events,'map_w',d.map_w,'score_w',d.score_w(:,1:3)));
                    old=u3_trace(q,[],seed,16,true,medium=M,method="hybrid",terminal_depth_m=cfg.terminal_m, ...
                        cone_directions=cfg.base_K,time_s=t,detail=false);
                    assert(isequal(r.status,old.status) && isequal(r.order,old.order));
                    mapDiff=max(abs(r.map_w-old.map_w),[],'all');
                    posDiff=max(abs(r.position_m-old.position_m),[],'all');
                    scoreDiff=max(abs(r.score_w-old.score_w),[],'all');
                    assert(posDiff<=cfg.invariants.position_compatibility_m && mapDiff<1e-17 && scoreDiff<1e-17);
                    atomic(fullfile(root,'原始','旧估计器一致性.mat'), ...
                        struct('mapDiff',mapDiff,'scoreDiff',scoreDiff,'posDiff',posDiff));
                end
            end
        end
    end

    function out=run(q,M,seed,t,design)
        out=p6_trace(q,[],seed,cfg.steps,true,medium=M,method="hybrid",time_s=t, ...
            proposal=design,terminal_depth_m=cfg.terminal_m,cone_directions=cfg.base_K,detail=false);
    end

    function limits()
        q=p;
        q.packets=1024;
        q.scattering=0; q.mie=false;
        z=run(q,[],cfg.mc_seeds(1),0,"legacy");
        assert(isempty(z.events) && all(z.score_w==0,'all') && abs(z.closure_rel)<1e-12);
        c=299792458;
        dir=[0,0,1;0.1,0,sqrt(.99)];
        [px,~,S,status,~,J]=p6_advance(zeros(2,3),dir,[inf;inf],p.distance_m,[]);
        expected=p.distance_m./dir(:,3);
        assert(all(status==1) && all(px(:,3)==p.distance_m) && all(S==expected) && all(J==0));
        M=ds_medium(p,zeros(p.grid,p.grid,p.layers),cfg.steps);
        M.profile=1; M.grid_half=M.half;
        indexArea=1e-6;
        M.projected(:)=indexArea;
        [~,~,s1,st1,~,I16]=p6_advance([0 0 0],[0 0 1],inf,p.distance_m,M);
        M.hmax=M.hmax/2;
        [~,~,s2,st2,~,I32]=p6_advance([0 0 0],[0 0 1],inf,p.distance_m,M);
        goal=p.layers*indexArea;
        assert(st1==1 && st2==1 && abs(s1-p.distance_m)<1e-10 && abs(s2-p.distance_m)<1e-10);
        assert(abs(I16/goal-1)<.001 && abs(I32/goal-1)<abs(I16/goal-1));
        checks=struct('expected_dn_m',goal,'integral16_m',I16,'integral32_m',I32, ...
            'straight_time_s',p.water_index*S/c,'non_scattering_returns',size(z.events,1));
        atomic(fullfile(root,'原始','解析光程核验.mat'),checks);
        fprintf('PASS analytic straight and patterned index integral.\n');
    end
end

function check_scores(r,p)
E=r.events;
assert(size(E,2)==23 && abs(r.closure_rel)<1e-10);
assert(all(E(:,2)>=1) && all(E(:,18)>0) && all(isfinite(E(:,16:18)),'all'));
assert(all(E(:,16)>=p.distance_m-1e-8) && all(E(:,7)==p.distance_m));
n=p.packets;
for region=1:3
    remade=accumarray(E(:,1),E(:,18).*E(:,18+region),[n 1]);
    assert(max(abs(remade-r.score_w(:,region)))<1e-17);
end
mask=E(:,19)>0;
ix=min(p.grid,floor((E(mask,5)+p.window_m/2)/(p.window_m/p.grid))+1);
iy=min(p.grid,floor((E(mask,6)+p.window_m/2)/(p.window_m/p.grid))+1);
remade=accumarray([iy,ix],E(mask,18),[p.grid,p.grid]);
assert(max(abs(remade-r.map_w),[],'all')<1e-17);
end

function atomic(path,s)
tmp=[path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end


