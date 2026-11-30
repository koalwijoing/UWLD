function p6_depth_probe()
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
old=fullfile(research,'动态散射估计器与应用验收_20261129');
addpath(old,root,fullfile(research,'阶段四配对功率矩独立验收_20261130'));
study=jsondecode(fileread(fullfile(root,'增补取样诊断协议.json')));
base=jsondecode(fileread(fullfile(root,'冻结协议.json')));
p=u4_setup(old);
p.packets=study.parents_per_group;
p.wave_seed=study.wave_seed; p.frames=study.frame;
u7_wave_selected(p,[],@test,study.frame);
    function test(~,t,~,phase)
        M=ds_medium(p,phase,base.steps); M.profile=1; M.grid_half=M.half;
        for depth=study.candidates_m(:).'
            for seed=study.mc_seeds(:).'
                dest=fullfile(root,'原始',sprintf('depth_%03d_%d.mat',round(depth*100),seed));
                if isfile(dest), continue; end
                t0=cputime;
                a=p6_trace(p,[],seed,base.steps,true,medium=M,method="hybrid",detail=false, ...
                    terminal_depth_m=depth,cone_directions=study.directions_per_event,time_s=t);
                r=struct('events',a.events,'score_w',a.score_w(:,1:3),'net_closure',a.closure_rel, ...
                         'map_w',a.map_w,'depth_m',depth,'mc_seed',seed,'cpu_s',cputime-t0);
                assert(abs(a.closure_rel)<1e-10);
                tmp=[dest,'.partial'];
                save(tmp,'-struct','r','-v7'); assert(movefile(tmp,dest));
                fprintf('Probe terminal %.2f m, MC %d, %.2f CPU s\n',depth,seed,r.cpu_s);
            end
        end
    end
end

