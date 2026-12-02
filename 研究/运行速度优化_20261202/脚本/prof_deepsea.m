function prof_deepsea()
% 计时 100 m 深海清水配置的 uwld_run 各段（force=true，不读缓存；不改生产代码）。
% 只改计时相关参数：水质、距离、窗口、网格、孔径、视场；功率等不影响耗时。
addpath('E:/UWLD');
fprintf('DS MATLAB %s threads %d\n',version,maxNumCompThreads);
try
    fprintf('DS GPU canUseGPU=%d count=%d\n',canUseGPU,gpuDeviceCount);
    if gpuDeviceCount>0, g = gpuDevice; fprintf('DS GPU %s, %.1f GB, compute %s\n',g.Name,g.TotalMemory/1e9,g.ComputeCapability); end
catch err
    fprintf('DS GPU unavailable: %s\n',err.message);
end
base = uwld_defaults();
base.distance_m = 100; base.wavelength_m = 450e-9; base.waist_m = 0.05;
base.window_m = 0.2; base.grid = 288; base.absorption = 0.04; base.scattering = 0.01;
base.main_radius_m = 0.05; base.comparison_radius_m = 0.01; base.fov_deg = 10;
base.mc_count = 1;
cases = {
  'static_1f',      false, 1,  0, 8192,   32;
  'static_research',false, 1,  0, 768000, 256;
  'turb_10f_L0',    true,  10, 0, 8192,   32;
  'turb_51f_L6',    true,  51, 6, 8192,   32};
for c = 1:size(cases,1)
    p = base;
    p.turbulence = cases{c,2}; p.frames = cases{c,3}; p.subharmonic_levels = cases{c,4};
    p.packets = cases{c,5}; p.directions = cases{c,6};
    t = tic;
    r = uwld_run(p,[],p.subharmonic_levels,true);
    wall = toc(t);
    m = r.waves{1}.metrics;
    fprintf('DS %-16s grid %d frames %d levels %d packets %d dirs %d: wall %.1f s = scatter %.1f + wave %.1f + other %.1f; 50 mm ballistic %.3e W, scatter %.3e W\n', ...
        cases{c,1},p.grid,p.frames,p.subharmonic_levels,p.packets,p.directions,wall, ...
        r.execution.scatter_elapsed_s,sum(r.execution.wave_elapsed_s), ...
        wall-r.execution.scatter_elapsed_s-sum(r.execution.wave_elapsed_s), ...
        m.aperture1_ballistic_w(1),m.aperture1_scatter_w(1));
end
end
