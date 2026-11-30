function u4_run_main(task,id)
root=fileparts(mfilename('fullpath'));
p=u4_setup(root);
switch string(task)
    case "static"
        for family=655101:655103
            if id~=0 && id~=family, continue; end
            for block=1:47
                N=min(16384,768000-(block-1)*16384);
                seed=family*1000+block;
                out=fullfile(root,'静态参考',sprintf('ref_%d_%03d.mat',family,block));
                if isfile(out), continue; end
                p.packets=N;
                c=cputime; t=tic;
                r=u3_trace(p,[],seed,16,true,method="hybrid",proposal="region",terminal_depth_m=p.distance_m,detail=false);
                batch=struct('family',family,'block',block,'seed',seed,'N',N,'config',p, ...
                    'method','region_all','cpu_s',cputime-c,'wall_s',toc(t));
                r=rmfield(r,'strongest_conditional');
                save_run(out,r,batch);
            end
            fprintf('Static independent reference %d: 768000 parents complete.\n',family);
        end
    case "pair"
        p.packets=16384;
        w=uwld_wave(p,[],1);
        if id==655201, zero_regression(root,p); end
        for block=1:4
            seed=id*1000+block;
            out=fullfile(root,'配对差分',sprintf('pair_%d_%03d.mat',id,block));
            if isfile(out), continue; end
            c=cputime; t=tic;
            dynamic=u3_trace(p,w.phase_rad,seed,16,true,method="hybrid",terminal_depth_m=.6,detail=false);
            directCpu=cputime-c;
            static=u3_trace(p,[],seed,16,true,method="hybrid",terminal_depth_m=.6,detail=false);
            assert(isequal(dynamic.first_flight_m,static.first_flight_m));
            assert(isequal(dynamic.launch_weight,static.launch_weight));
            assert(abs(dynamic.closure_rel)<1e-10 && abs(static.closure_rel)<1e-10);
            batch=struct('family',id,'block',block,'seed',seed,'N',p.packets,'config',p,'cpu_s',cputime-c, ...
                'direct_cpu_s',directCpu,'wall_s',toc(t));
            dynamic=rmfield(dynamic,'strongest_conditional');
            static=rmfield(static,'strongest_conditional');
            delta=dynamic.map_w-static.map_w;
            temp=[out,'.partial']; save(temp,'dynamic','static','delta','batch','-v7'); movefile(temp,out);
            fprintf('Paired family %d block %d, %.2f s.\n',id,block,batch.wall_s);
        end
    case "bias"
        p.packets=16384;
        w=uwld_wave(p,[],1);
        for block=1:2
            seed=id*1000+block;
            out=fullfile(root,'偏差审查',sprintf('confirm_%d_%03d.mat',id,block));
            if isfile(out), continue; end
            c=cputime; t=tic;
            r=u3_trace(p,w.phase_rad,seed,16,true,method="hybrid",proposal="region",terminal_depth_m=p.distance_m);
            batch=struct('family',id,'block',block,'seed',seed,'N',p.packets,'config',p, ...
                'method','region_all','cpu_s',cputime-c,'wall_s',toc(t));
            save_run(out,r,batch);
            fprintf('Bias audit family %d block %d, R3 %.6g uW.\n',id,block,sum(r.score_w(:,2))*1e6);
        end
    otherwise
        error('Unknown task.');
end
end

function zero_regression(root,p)
p.packets=512;
a=u3_trace(p,zeros(p.grid,p.grid,p.layers),655299,16,true,method="hybrid",terminal_depth_m=.6);
b=u3_trace(p,[],655299,16,true,method="hybrid",terminal_depth_m=.6);
d=max(vecnorm(a.position_m-b.position_m,2,2));
v=max(abs(a.map_w-b.map_w),[],'all');
assert(d<1e-9 && v<1e-16 && isequal(a.status,b.status) && isequal(a.order,b.order));
checks=struct('max_receiver_position_error_m',d,'max_map_error_w',v, ...
    'identical_exit_and_order',true,'parents',p.packets);
f=fopen(fullfile(root,'配对差分','零湍流回归.json'),'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(checks,'PrettyPrint',true)); fclose(f);
end

function save_run(path,r,batch)
assert(abs(r.closure_rel)<1e-10);
assert(abs(sum(r.map_w,'all')-sum(r.score_w(:,1)))<1e-16);
temp=[path,'.partial']; save(temp,'r','batch','-v7'); movefile(temp,path);
end
