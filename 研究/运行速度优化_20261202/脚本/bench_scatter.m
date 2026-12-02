function bench_scatter(codeDir,tag,threads)
% 在指定代码副本上直接调用 uwld_scatter（不经缓存），记录耗时与完整输出，供逐位比对。
% 三组 100 m 配置：默认界面、5 m 研究常用档（76288 包 × 32 方向）、10 m 大预算档（768000 包 × 256 方向，只跑 1 个种子）。
if nargin<3, threads = maxNumCompThreads; end
maxNumCompThreads(threads);
addpath(codeDir,'-begin');
assert(strcmpi(fileparts(which('uwld_scatter')),codeDir),'uwld_scatter 未解析到 %s',codeDir);
cfg = {'gui_default',  8192, 32, 2;
       'study_76k',   76288, 32, 1;
       'large_768k', 768000, 256, 1};
out = 'C:/Users/qq226/AppData/Local/Temp/aud/speed';
fprintf('BENCH %s threads %d MATLAB %s\n',tag,maxNumCompThreads,version);
for c = 1:size(cfg,1)
    p = uwld_defaults();
    p.distance_m = 100;
    p.packets = cfg{c,2}; p.directions = cfg{c,3}; p.mc_count = cfg{c,4};
    n = p.grid; dx = p.window_m/n; nodes = ((0:n-1)-n/2)*dx;
    t = tic; c0 = cputime;
    s = uwld_scatter(p,nodes);
    wall = toc(t); cpu = cputime-c0;
    fprintf('BENCH %s %s packets %d directions %d seeds %d: wall %.2f s cpu %.2f s; window %.6e W, aperture %s W\n', ...
        tag,cfg{c,1},p.packets,p.directions,p.mc_count,wall,cpu,sum(s.map_w,'all'),mat2str(s.aperture_w,6));
    save(fullfile(out,sprintf('scatter_%s_%s.mat',tag,cfg{c,1})),'s','wall','cpu','-v7');
end
end
