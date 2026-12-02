function thread_test()
% 结果是否与 MATLAB 计算线程数无关（逐位比较）。用代码副本 base，直接调用求解器，不经缓存。
% 波动：100 m 深海清水，288 网格，6 帧，6 级子谐波。散射：5 m 研究参考水体，8192 包 × 32 方向，1 个种子；
% 以及 100 m 深海清水，76800 包 × 256 方向，1 个种子。
code = fullfile(tempdir,'aud','speed','base');
addpath(code,'-begin');
assert(strcmpi(fileparts(which('uwld_wave')),code),'uwld_wave resolved to %s',which('uwld_wave'));
fprintf('THR MATLAB %s, default threads %d, logical cores %d\n',version,maxNumCompThreads, ...
    feature('numcores'));
pw = deepsea(); pw.turbulence = true; pw.frames = 6; pw.subharmonic_levels = 6;
ps5 = uwld_defaults(); ps5.mc_count = 1;
psd = deepsea(); psd.packets = 76800; psd.directions = 256; psd.mc_count = 1;
threads = [6 1 14 20];
W = cell(size(threads)); S5 = W; SD = W;
for i = 1:numel(threads)
    maxNumCompThreads(threads(i));
    t = tic; W{i} = uwld_wave(pw); tw = toc(t);
    t = tic; S5{i} = uwld_scatter(ps5,nodes(ps5)); t5 = toc(t);
    t = tic; SD{i} = uwld_scatter(psd,nodes(psd)); td = toc(t);
    fprintf('THR threads %2d (actual %2d): wave %.2f s, scatter 5m %.2f s, scatter deep %.2f s | identical to 6 threads: wave %d, 5m %d, deep %d\n', ...
        threads(i),maxNumCompThreads,tw,t5,td,isequaln(W{i},W{1}),isequaln(S5{i},S5{1}),isequaln(SD{i},SD{1}));
end
for i = 2:numel(threads)
    if ~isequaln(W{i},W{1})
        d = abs(W{i}.power_w-W{1}.power_w); fprintf('THR wave %d vs 6: max abs diff %.3e W, rel %.3e\n',threads(i),max(d,[],'all'),max(d,[],'all')/max(W{1}.power_w,[],'all'));
    end
    for pair = {{'5m',S5},{'deep',SD}}
        X = pair{1}{2};
        if ~isequaln(X{i},X{1})
            f = fieldnames(X{1}); bad = f(~cellfun(@(k) isequaln(X{i}.(k),X{1}.(k)),f));
            d = abs(X{i}.map_w-X{1}.map_w);
            fprintf('THR scatter %s %d vs 6: fields differ %s; map max rel %.3e\n',pair{1}{1},threads(i),strjoin(bad,','), ...
                max(d,[],'all')/max(X{1}.map_w,[],'all'));
        end
    end
end
end

function p = deepsea()
p = uwld_defaults();
p.distance_m = 100; p.wavelength_m = 450e-9; p.waist_m = 0.05; p.window_m = 0.2; p.grid = 288;
p.absorption = 0.04; p.scattering = 0.01; p.main_radius_m = 0.05; p.comparison_radius_m = 0.01; p.fov_deg = 10;
end

function x = nodes(p)
n = p.grid; dx = p.window_m/n; x = ((0:n-1)-n/2)*dx;
end
