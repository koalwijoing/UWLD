function wave_check(poolSizes,only)
% 并行变体 v1/uwld_wave.m 与原版 base/uwld_wave.m 逐位比对（isequaln 整个输出结构体），并计时。
% 每个配置：原版一次；变体串行（UWLD_WORKERS=1）一次；变体在各线程池规模下各一次。
if nargin<1, poolSizes = [6 12]; end
root = fullfile(tempdir,'aud','speed');
baseDir = fullfile(root,'base'); v1Dir = fullfile(root,'v1');
addpath(baseDir,'-begin');
cfgs = configs();
if nargin>1, cfgs = cfgs(only); end
fprintf('WAVE MATLAB %s threads %d\n',version,maxNumCompThreads);
for c = 1:numel(cfgs)
    p = cfgs(c).p; pf = cfgs(c).phase_frames;
    use(baseDir,v1Dir,'base');
    t = tic; ref = uwld_wave(p,[],pf); tb = toc(t);
    use(baseDir,v1Dir,'v1');
    setenv('UWLD_WORKERS','1');
    t = tic; out = uwld_wave(p,[],pf); ts = toc(t);
    fprintf('WAVE %-22s base %6.2f s | v1 serial %6.2f s identical %d\n',cfgs(c).name,tb,ts,isequaln(out,ref));
    setenv('UWLD_WORKERS','');
    for w = poolSizes
        delete(gcp('nocreate'));
        parpool('Threads',w);
        t = tic; out = uwld_wave(p,[],pf); tp = toc(t);
        used = 'pool';
        if ~isempty(pf) || numel(ref.time_s)<2, used = 'serial (by rule)'; end
        fprintf('WAVE %-22s v1 %2d threads %6.2f s (x%.2f vs base) identical %d [%s]\n', ...
            cfgs(c).name,w,tp,tb/tp,isequaln(out,ref),used);
    end
    delete(gcp('nocreate'));
end
end

function use(baseDir,v1Dir,which_)
if strcmp(which_,'v1')
    addpath(v1Dir,'-begin');
else
    if contains(path,v1Dir), rmpath(v1Dir); end
end
clear uwld_wave uwld_parallel_pool
got = fileparts(which('uwld_wave'));
assert(strcmpi(got,eval([which_ 'Dir'])),'uwld_wave resolved to %s',got);
end

function c = configs()
d = uwld_defaults();
deep = d; deep.distance_m = 100; deep.wavelength_m = 450e-9; deep.waist_m = 0.05; deep.window_m = 0.2;
deep.grid = 288; deep.absorption = 0.04; deep.scattering = 0.01; deep.turbulence = true;
c = struct('name',{},'p',{},'phase_frames',{});
a = deep; a.frames = 51; a.subharmonic_levels = 6;            c(end+1) = struct('name','deep100_288_51f_L6','p',a,'phase_frames',[]);
b = d; b.turbulence = true; b.frames = 10;                    c(end+1) = struct('name','ref5m_144_10f_L0','p',b,'phase_frames',[]);
m = d; m.turbulence = true; m.frames = 8; m.subharmonic_levels = 3;
m.pointing_series = [0 0 0 0 0; 0.4 1e-3 -5e-4 2e-4 -1e-4];  c(end+1) = struct('name','moving_144_8f_L3','p',m,'phase_frames',[]);
g = d; g.turbulence = true; g.frames = 6; g.layers = 40; g.velocity_mode = 'uniform'; g.vx_m_s = 0.003; g.vy_m_s = -0.001;
g.phase_profile = [0 4e-6 1e-6; 1 8e-6 2e-6]; g.turbulence_spectrum = 'von_karman';
                                                               c(end+1) = struct('name','layers40_profile_vk','p',g,'phase_frames',[]);
z = d; z.turbulence = true; z.frames = 5; z.velocity_mode = 'uniform'; z.vx_m_s = 0; z.vy_m_s = 0;
                                                               c(end+1) = struct('name','frozen_zero_velocity','p',z,'phase_frames',[]);
h = d; h.turbulence = true; h.frames = 6;                     c(end+1) = struct('name','phase_capture_1_3','p',h,'phase_frames',[1 3]);
s = d; s.turbulence = false; s.frames = 4;                    c(end+1) = struct('name','no_turbulence','p',s,'phase_frames',[]);
end
