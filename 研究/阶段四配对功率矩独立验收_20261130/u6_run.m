function u6_run(worker,phase)
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
previous=fullfile(research,'动态散射阶段四短序列_20261129');
dependencies=fullfile(research,'动态散射估计器与应用验收_20261129');
addpath(root,previous,dependencies);
cfg=jsondecode(fileread(fullfile(root,'冻结协议.json')));
p=u4_setup(dependencies);
p.frames=20;
p.fps=25;
mode=string(phase);
if mode=="static"
    x=(.5:p.grid-.5)*p.window_m/p.grid-p.window_m/2;
    for group=worker:3:cfg.static_reference.groups_additional
        for block=1:cfg.static_reference.blocks
            sample("static",0,group,block,p,[],[],0,x);
        end
    end
    return
end
ids=find([cfg.snapshots.wave]==657000+worker);
p.wave_seed=657000+worker;
frames=[cfg.snapshots(ids).frame];
u5_wave_stream(p,[],@snapshot,frames);

    function snapshot(frame,t,field,phi)
        j=ids(frames==frame);
        baseline=field*exp(-(p.absorption+p.scattering)*p.distance_m);
        q=(baseline+circshift(baseline,-1,2))/2;
        ballistic=(q+circshift(q,-1,1))/2;
        x=(.5:p.grid-.5)*p.window_m/p.grid-p.window_m/2;
        path=fullfile(root,'原始',['snapshot',num2str(j),'.mat']);
        if ~isfile(path)
            atomic(path,struct('ballistic',ballistic,'x_m',x,'p',p,'t',t,'frame',frame));
        end
        medium=make_medium(p,phi,16);
        if mode=="paired" || mode=="main"
            for group=1:cfg.paired.groups
                for block=1:cfg.paired.blocks
                    sample("paired",j,group,block,p,phi,medium,t,x);
                end
            end
        end
        if mode=="reference" || mode=="main"
            % 完成全部 256k 前缀，再追迹剩余独立块。
            for block=1:cfg.direct_reference.blocks
                for group=1:cfg.direct_reference.groups
                    sample("reference",j,group,block,p,phi,medium,t,x);
                end
            end
        end
        if mode=="audit"
            audit(j,p,phi,medium,t);
        end
    end

    function sample(kind,j,group,block,p,phi,medium,t,x)
        fname=sprintf('%s_%d_%d_%02d.mat',kind,j,group,block);
        path=fullfile(root,'原始',fname);
        if isfile(path), return; end
        switch kind
            case "paired"
                offset=2000000;
                N=cfg.paired.block_parents;
            case "reference"
                offset=3000000;
                N=cfg.direct_reference.block_parents;
            case "static"
                offset=4000000;
                N=cfg.static_reference.block_parents;
        end
        seed=offset+10000*j+100*group+block;
        p.packets=N;
        ticCpu=cputime;
        dynamic=trace(p,phi,medium,seed,t,kind=="paired","hybrid","legacy",.6,16,false);
        cpu_dynamic=cputime-ticCpu;
        row=struct('kind',char(kind),'j',j,'group',group,'block',block,'seed',seed,'N',N, ...
            'mom',score_moments(dynamic.map_w,x),'power_w',sum(dynamic.score_w,1), ...
            'closure',dynamic.closure_rel,'cpu_dynamic',cpu_dynamic);
        if kind=="paired"
            ticCpu=cputime;
            static=trace(p,[],[],seed,t,true,"hybrid","legacy",.6,16,false);
            row.cpu_static=cputime-ticCpu;
            assert(isequal(static.first_flight_m,dynamic.first_flight_m) && isequal(static.launch_weight,dynamic.launch_weight));
            row.static_mom=score_moments(static.map_w,x);
            row.static_power_w=sum(static.score_w,1);
            row.static_closure=static.closure_rel;
        end
        atomic(path,struct('row',row));
        fprintf('%s snapshot %d group %d block %d, %.2f CPU s\n',kind,j,group,block,cpu_dynamic);
    end

    function audit(j,p,phi,med,t)
        if ~ismember(j,[1,4,6]), return; end
        p.packets=8192;
        variants={ "analog","legacy",.6,16; "stratified","legacy",.6,16; ...
                   "hybrid","legacy",.6,16; "hybrid","region",.6,16; ...
                   "hybrid","region",10,16; "hybrid","region",10,32 };
        for k=1:3
            path=fullfile(root,'原始',sprintf('audit_%d_%d.mat',j,k));
            if isfile(path), continue; end
            seed=5000000+j*100+k;
            b=cell(size(variants,1),1);
            for v=1:size(variants,1)
                run=trace(p,phi,med,seed,t,true,variants{v,:},true);
                b{v}=rmfield(run,{'map_w','conditional_map_w'});
                fprintf('audit snapshot %d group %d variant %d\n',j,k,v);
            end
            atomic(path,struct('b',{b},'seed',seed,'variants',{variants}));
        end
    end
end

function r=trace(p,phi,medium,seed,t,paired,method,proposal,depth,steps,detail)
if steps~=16, medium=make_medium(p,phi,steps); end
r=u3_trace(p,[],seed,steps,paired,method=method,proposal=proposal,medium=medium, ...
    cone_directions=8,terminal_depth_m=depth,time_s=t,detail=detail);
assert(abs(r.closure_rel)<1e-10);
end

function m=make_medium(p,phi,steps)
m=ds_medium(p,phi,steps);
m.grid_half=m.half;
m.profile=1;
end

function v=score_moments(map,x)
[X,Y]=meshgrid(x);
part=max(abs(X),abs(Y))<=.003;
v=zeros(2,6);
features={ones(size(X)),X,Y,X.^2,Y.^2,X.*Y};
for k=1:numel(features)
    density=map.*features{k};
    v(:,k)=[sum(density,'all'); sum(density(part))];
end
end

function atomic(path,value)
temp=[path,'.partial'];
save(temp,'-struct','value','-v7');
assert(movefile(temp,path));
end

