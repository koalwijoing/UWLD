function u5_run(task,worker)
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
addpath(root,fullfile(research,'动态散射估计器与应用验收_20261129'));
p=u4_setup(fullfile(research,'动态散射估计器与应用验收_20261129'));
p.frames=20;
p.fps=25;
p.packets=16384;
families=[656101,656102,656103];
n=p.grid;
dx=p.window_m/n;
nodes=(0:n-1)*dx-p.window_m/2;
edges=[nodes-dx/2,nodes(end)+dx/2];
radius=[p.main_radius_m,p.comparison_radius_m];
mask1=uwld_disk_cells(nodes,edges,dx,radius(1),[0,0]);
mask2=uwld_disk_cells(nodes,edges,dx,radius(2),[0,0]);
mask={mask1,mask2};
factor=exp(-(p.absorption+p.scattering)*p.distance_m);
switch string(task)
    case "static"
        for seed=families
            path=fullfile(root,'静态基线',sprintf('matched_%d.mat',seed));
            if isfile(path), continue; end
            r=trace(p,[],seed,0,16);
            q=trim(r);
            save(path,'q','seed','p','-v7');
        end
        clean=p;
        clean.turbulence=false;
        clean.frames=1;
        w=uwld_wave(clean);
        cleanBallistic=measure_ballistic(w.power_w);
        path=fullfile(root,'静态基线','无湍流弹道.mat');
        if ~isfile(path), save(path,'cleanBallistic','p','-v7'); end
        test=p;
        test.frames=3;
        test.grid=96;
        u=uwld_wave(test,[],[1,3]);
        v=u5_wave_stream(test,[],@compare,[1,3]);
        assert(isequal(u.power_w,v.power_w));
        fprintf('PASS streamed phases and ballistic frames bitwise identical.\n');
    case "wave"
        p.wave_seed=worker;
        assert(ismember(worker,[638000,638001,638002]));
        u5_wave_stream(p,[],@frame_process);
    case "key"
        p.wave_seed=638001;
        assert(ismember(worker,[656301,656302,656303]));
        u5_wave_stream(p,[],@key_run,20);
    case "temporal"
        p.wave_seed=638000;
        p.fps=50;
        p.frames=39;
        w=uwld_wave(p);
        ballistic=zeros(n,n,p.frames);
        for j=1:p.frames
            b=measure_ballistic(w.power_w(:,:,j));
            ballistic(:,:,j)=b.map_w;
        end
        save(fullfile(root,'关键帧','弹道50fps共享相位.mat'),'ballistic','p','-v7');
        fprintf('PASS 50 fps control done with shared frozen-flow field.\n');
    otherwise
        error('Unknown task.');
end

    function compare(j,t,b,phi)
        ids=[1,3];
        ix=find(ids==j);
        assert(t==u.phase_time_s(ix));
        assert(isequal(b,u.power_w(:,:,j)) && isequal(phi,u.phase_rad(:,:,:,ix)));
    end

    function frame_process(frame,t,b,phase)
        filename=fullfile(root,'原始帧',sprintf('wave%d_frame%03d.mat',p.wave_seed,frame));
        if isfile(filename), return; end
        B=measure_ballistic(b);
        rays=cell(1,3); CPU_s=zeros(1,3);
        for i=1:3
            c=cputime;
            rays{i}=trim(trace(p,phase,families(i),t,16));
            CPU_s(i)=cputime-c;
        end
        tmp=[filename,'.partial'];
        save(tmp,'B','rays','p','t','frame','families','CPU_s','-v7');
        assert(movefile(tmp,filename));
        fprintf('Wave %d frame %2d, t %.3f s, MC CPU %.2f s.\n',p.wave_seed,frame,t,sum(CPU_s));
    end

    function key_run(frame,t,b,phase)
        B=measure_ballistic(b);
        Ntotal=256000;
        count=0;
        for k=1:ceil(Ntotal/16384)
            name=fullfile(root,'关键帧',sprintf('key_%d_%02d.mat',worker,k));
            key=p;
            key.packets=min(16384,Ntotal-count);
            count=count+key.packets;
            if isfile(name), continue; end
            seed=worker*1000+k;
            c=cputime; w=tic;
            r=trim(trace(key,phase,seed,t,16));
            batch=struct('family',worker,'seed',seed,'N',key.packets,'t',t,'frame',frame, ...
                'CPU_s',cputime-c,'wall_s',toc(w),'config',key);
            tmp=[name,'.partial']; save(tmp,'r','batch','B','-v7'); assert(movefile(tmp,name));
            fprintf('Key frame family %d block %d cumulative %d.\n',worker,k,count);
        end
        % 只在小样本上用相同历史复核步长，不增加正式总包数。
        if worker==656301
            diag=p; diag.packets=4096;
            a=trace(diag,phase,656401,t,16);
            b=trace(diag,phase,656401,t,32);
            report=struct('N',diag.packets,'same_exit_count',nnz(a.status==b.status), ...
                'same_order_count',nnz(a.order==b.order),'max_landing_delta_m',max(vecnorm(a.position_m-b.position_m,2,2)), ...
                'power16_w',sum(a.score_w,1),'power32_w',sum(b.score_w,1), ...
                'difference3mm_w',sum(b.score_w(:,2)-a.score_w(:,2)));
            save(fullfile(root,'关键帧','关键帧16与32步.mat'),'report','a','b','-v7');
        end
    end

    function B=measure_ballistic(b)
        raw=b*factor;
        q=(raw+circshift(raw,-1,2))/2;
        map=(q+circshift(q,-1,1))/2;
        aperture=[sum(raw(mask{1}.index).*mask{1}.weight),sum(raw(mask{2}.index).*mask{2}.weight)];
        assert(abs(sum(map,'all')-p.input_w*factor)<1e-13*p.input_w);
        B=struct('map_w',map,'aperture_w',[sum(map,'all'),aperture],'x_m',nodes+dx/2);
    end
end

function ray=trace(p,phase,seed,time,steps)
ray=u3_trace(p,phase,seed,steps,true,method="hybrid",cone_directions=8,terminal_depth_m=.6,time_s=time,detail=false);
assert(abs(ray.closure_rel)<1e-10);
end

function q=trim(r)
q=rmfield(r,{'strongest_conditional','conditional_map_w'});
end
