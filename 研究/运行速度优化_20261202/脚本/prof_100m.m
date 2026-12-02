function prof_100m()
% 剖析 100 m 单跨在默认界面参数下的运行时间（不改生产代码，结果只写到临时目录）。
% 两组：A 静态（无湍流，1 帧），B 动态（湍流，默认 10 帧、0 级子谐波）。
% 每组用 force=true 跳过缓存，记录 uwld_run 内散射 MC 与波动传播的分段耗时，并输出 profile 热点。
root = 'E:/UWLD';
addpath(root);
out = 'C:/Users/qq226/AppData/Local/Temp/aud/speed';
cases = {'A_static', false, 1; 'B_dynamic', true, 10};
fprintf('PROF MATLAB %s, maxNumCompThreads %d\n',version,maxNumCompThreads);
for c = 1:size(cases,1)
    p = uwld_defaults();
    p.distance_m = 100;
    p.turbulence = cases{c,2};
    p.frames = cases{c,3};
    t0 = tic;
    profile clear; profile on -timer cpu
    r = uwld_run(p,[],p.subharmonic_levels,true);
    profile off
    wall = toc(t0);
    info = profile('info');
    ft = info.FunctionTable;
    [~,order] = sort([ft.TotalTime],'descend');
    fprintf('PROF %s grid %d frames %d packets %d mc %d nee %d directions %d: wall %.1f s; scatter %.1f s; wave %.1f s\n', ...
        cases{c,1},p.grid,p.frames,p.packets,p.mc_count,p.nee,p.directions,wall, ...
        r.execution.scatter_elapsed_s,sum(r.execution.wave_elapsed_s));
    for k = order(1:min(25,numel(order)))
        fprintf('  HOT %-60s total %7.2f s self %7.2f s calls %d\n',ft(k).FunctionName,ft(k).TotalTime, ...
            ft(k).TotalTime-sum([ft(k).Children.TotalTime]),ft(k).NumCalls);
    end
    res = struct('case',cases{c,1},'wall_s',wall,'execution',r.execution,'aperture_joint_w',r.waves{1}.metrics{:,end});
    save(fullfile(out,sprintf('prof_%s.mat',cases{c,1})),'res');
end
end
