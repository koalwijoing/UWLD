function scatter_check(poolSizes,only)
% 并行变体 v2/uwld_scatter.m 与原版逐位比对（isequaln 整个输出结构体），并计时。
if nargin<1, poolSizes = [6 10]; end
root = fullfile(tempdir,'aud','speed');
baseDir = fullfile(root,'base'); v2Dir = fullfile(root,'v2');
addpath(baseDir,'-begin');
cfgs = configs();
if nargin>1, cfgs = cfgs(only); end
fprintf('SCAT MATLAB %s threads %d\n',version,maxNumCompThreads);
for c = 1:numel(cfgs)
    p = cfgs(c).p;
    n = p.grid; dx = p.window_m/n; x = ((0:n-1)-n/2)*dx;
    use(baseDir,v2Dir,'base');
    t = tic; ref = uwld_scatter(p,x); tb = toc(t);
    use(baseDir,v2Dir,'v2');
    setenv('UWLD_WORKERS','1');
    t = tic; out = uwld_scatter(p,x); ts = toc(t);
    fprintf('SCAT %-24s base %7.2f s | v2 serial %7.2f s identical %d\n',cfgs(c).name,tb,ts,isequaln(out,ref));
    setenv('UWLD_WORKERS','');
    for w = poolSizes
        delete(gcp('nocreate'));
        parpool('Threads',w);
        t = tic; out = uwld_scatter(p,x); tp = toc(t);
        fprintf('SCAT %-24s v2 %2d threads %7.2f s (x%.2f vs base) identical %d\n',cfgs(c).name,w,tp,tb/tp,isequaln(out,ref));
        if ~isequaln(out,ref)
            f = fieldnames(ref); bad = f(~cellfun(@(k) isequaln(out.(k),ref.(k)),f));
            fprintf('SCAT   differing fields: %s; map max rel %.3e\n',strjoin(bad,','), ...
                max(abs(out.map_w-ref.map_w),[],'all')/max(ref.map_w,[],'all'));
        end
    end
    delete(gcp('nocreate'));
end
end

function use(baseDir,v2Dir,which_)
if strcmp(which_,'v2')
    addpath(v2Dir,'-begin');
else
    if contains(path,v2Dir), rmpath(v2Dir); end
end
clear uwld_scatter uwld_parallel_pool
got = fileparts(which('uwld_scatter'));
assert(strcmpi(got,eval([which_ 'Dir'])),'uwld_scatter resolved to %s',got);
end

function c = configs()
d = uwld_defaults();
deep = d; deep.distance_m = 100; deep.wavelength_m = 450e-9; deep.waist_m = 0.05; deep.window_m = 0.2;
deep.grid = 288; deep.absorption = 0.04; deep.scattering = 0.01;
deep.main_radius_m = 0.05; deep.comparison_radius_m = 0.01; deep.fov_deg = 10;
c = struct('name',{},'p',{});
a = deep; a.packets = 768000; a.directions = 256; a.mc_count = 1;   c(end+1) = struct('name','deep100_768k_256_1seed','p',a);
b = d;                                                               c(end+1) = struct('name','gui_default_5m','p',b);
e = d; e.distance_m = 100; e.packets = 8192;                         c(end+1) = struct('name','turbid100_8k_32_2seeds','p',e);
f = d; f.grid = 288; f.packets = 76288; f.mc_count = 2; f.dual = false; c(end+1) = struct('name','ref5m_288_76k_nodual','p',f);
g = d; g.phase_kind = 'petzold'; g.packets = 20000;                  c(end+1) = struct('name','petzold_5m_20k','p',g);
h = d; h.nee = false; h.packets = 50000;                             c(end+1) = struct('name','analog_noNEE_5m','p',h);
end
