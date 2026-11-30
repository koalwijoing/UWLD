function u7_sequence(worker,task,shard,shards)
if nargin<3, shard=1; shards=1; end
verifyDir=fileparts(mfilename('fullpath'));
accept=jsondecode(fileread(fullfile(verifyDir,'结果','验收判定.json')));
assert(accept.complete && accept.passed,'配对功率矩尚未通过，禁止扩展。');
root=fullfile(verifyDir,'100帧独立扩展');
cfg=jsondecode(fileread(fullfile(root,'冻结协议.json')));
research=fileparts(verifyDir);
old=fullfile(research,'动态散射阶段四短序列_20261129');
dep=fullfile(research,'动态散射估计器与应用验收_20261129');
addpath(old,dep);
p=u4_setup(dep);
p.wave_seed=cfg.wave_seeds(worker);
p.packets=cfg.parents_per_group;
n=p.grid;
dx=p.window_m/n;
nodes=(0:n-1)*dx-p.window_m/2;
edges=[nodes-dx/2,nodes(end)+dx/2];
radii=[p.main_radius_m,p.comparison_radius_m];
weight={uwld_disk_cells(nodes,edges,dx,radii(1),[0,0]),uwld_disk_cells(nodes,edges,dx,radii(2),[0,0])};
mode=string(task);

switch mode
    case "main"
        p.fps=25;
        p.frames=100;
        u7_wave_selected(p,[],@frame_run,21:100);
    case "tail"
        p.fps=25;
        p.frames=100;
        u7_wave_selected(p,[],@frame_run,70:100);
    case "supplement"
        items=readmatrix(fullfile(root,'待补帧.csv'));
        frames=items(items(:,1)==p.wave_seed,2).';
        frames=frames(shard:shards:end);
        if isempty(frames), return; end
        p.fps=25; p.frames=100;
        u7_wave_selected(p,[],@frame_run,frames);
    case "temporal"
        assert(worker==1);
        p.fps=50; p.frames=199;
        u7_wave_selected(p,[],@frame_run,[cfg.temporal_same_index;cfg.temporal_mid_indices].');
    case "static"
        for group=1:numel(cfg.supplement_mc_seeds)
            seed=cfg.supplement_mc_seeds(group);
            path=fullfile(root,'原始',sprintf('static_%d.mat',seed));
            if isfile(path), continue; end
            q=trace([],seed,0);
            safe(path,struct('q',q,'seed',seed));
        end
    otherwise
        error('Unknown task');
end

    function frame_run(frame,t,raw,phi)
        suffix=string(mode);
        if mode=="tail", suffix="main"; end
        file=fullfile(root,'原始',sprintf('%s_%d_%03d.mat',suffix,p.wave_seed,frame));
        if isfile(file), return; end
        atten=raw*exp(-(p.absorption+p.scattering)*p.distance_m);
        sm=(atten+circshift(atten,-1,2))/2;
        map=(sm+circshift(sm,-1,1))/2;
        ap=[sum(map,'all'),sum(atten(weight{1}.index).*weight{1}.weight), ...
           sum(atten(weight{2}.index).*weight{2}.weight)];
        B=struct('map_w',map,'aperture_w',ap,'x_m',nodes+dx/2);
        medium=ds_medium(p,phi,16);
        medium.profile=1; medium.grid_half=medium.half;
        if mode=="supplement"
            families=cfg.supplement_mc_seeds;
        else
            families=cfg.mc_seeds;
        end
        rays=cell(1,numel(families));
        CPU_s=zeros(1,numel(families));
        for k=1:numel(families)
            mark=cputime;
            rays{k}=trace(medium,families(k),t);
            CPU_s(k)=cputime-mark;
        end
        safe(file,struct('B',B,'rays',{rays},'p',p,'frame',frame,'t',t,'families',families,'CPU_s',CPU_s));
        fprintf('%s seed %d frame %d t=%.2f, %.1f CPU s\n',mode,p.wave_seed,frame,t,sum(CPU_s));
    end

    function q=trace(medium,seed,t)
        ray=u3_trace(p,[],seed,16,true,medium=medium,method="hybrid", ...
            proposal="legacy",terminal_depth_m=.6,cone_directions=8,time_s=t,detail=false);
        assert(abs(ray.closure_rel)<1e-10);
        q=struct('map_w',ray.map_w,'score_w',ray.score_w(:,1:3),'first_flight_m',ray.first_flight_m, ...
            'launch_weight',ray.launch_weight,'closure_rel',ray.closure_rel);
    end
end

function safe(path,s)
tmp=[path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end





