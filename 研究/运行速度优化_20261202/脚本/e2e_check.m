function e2e_check(newDir)
% 端到端回归：同一组配置，原代码（base 副本）与新代码各跑一次 uwld_run(force=true)，
% 比较整个结果结构体；只排除 execution（耗时、缓存命中）与 source_version（源码哈希，按设计不同）。
root = fullfile(tempdir,'aud','speed');
baseDir = fullfile(root,'base');
addpath(baseDir,'-begin');
cfgs = configs();
fprintf('E2E MATLAB %s threads %d new=%s\n',version,maxNumCompThreads,newDir);
for c = 1:numel(cfgs)
    p = cfgs(c).p;
    addpath(baseDir,'-begin'); if contains(path,newDir), rmpath(newDir); end
    clear uwld_run uwld_wave uwld_scatter uwld_parallel_pool
    assert(strcmpi(fileparts(which('uwld_wave')),baseDir));
    t = tic; A = uwld_run(p,[],cfgs(c).levels,true); ta = toc(t);
    addpath(newDir,'-begin');
    clear uwld_run uwld_wave uwld_scatter uwld_parallel_pool
    assert(strcmpi(fileparts(which('uwld_wave')),newDir));
    t = tic; B = uwld_run(p,[],cfgs(c).levels,true); tb = toc(t);
    same = compare(A,B);
    pool = gcp('nocreate'); workers = 0; if ~isempty(pool), workers = pool.NumWorkers; end
    fprintf('E2E %-26s base %7.2f s | new %7.2f s (x%.2f, pool %d) | identical (excl. timing/source hash) %d\n', ...
        cfgs(c).name,ta,tb,ta/tb,workers,same);
end
end

function same = compare(A,B)
if ~iscell(A), A = {A}; B = {B}; end
same = numel(A)==numel(B);
for k = 1:numel(A)
    a = rmfield(A{k},{'execution','source_version'});
    b = rmfield(B{k},{'execution','source_version'});
    same = same && isequaln(a,b);
end
end

function c = configs()
d = uwld_defaults();
deep = d; deep.distance_m = 100; deep.wavelength_m = 450e-9; deep.waist_m = 0.05; deep.window_m = 0.2;
deep.grid = 288; deep.absorption = 0.04; deep.scattering = 0.01;
deep.main_radius_m = 0.05; deep.comparison_radius_m = 0.01; deep.fov_deg = 10;
c = struct('name',{},'p',{},'levels',{});
a = deep; a.turbulence = true; a.frames = 24; a.subharmonic_levels = 6; a.packets = 76800; a.directions = 256;
c(end+1) = struct('name','deep100_288_24f_L6_77k','p',a,'levels',6);
b = d; b.turbulence = true; b.frames = 10;
c(end+1) = struct('name','gui_default_compare_036','p',b,'levels',[0 3 6]);
r = d; r.grid = 288; r.turbulence = true; r.frames = 50; r.subharmonic_levels = 6;
r.packets = 384000; r.directions = 256; r.mc_count = 1;
c(end+1) = struct('name','ref5m_288_50f_L6_384k','p',r,'levels',6);
e = d; e.mode = 'preview';
c(end+1) = struct('name','preview','p',e,'levels',0);
end
