function check_100m()
% 只读核对：100 m 默认参数下，网格采样、窗口覆盖、弹道与散射功率量级是否合理。
addpath('E:/UWLD');
p = uwld_defaults(); p.distance_m = 100; p.turbulence = false; p.frames = 1;
lam = p.wavelength_m/p.water_index;
zr = pi*p.water_index*p.waist_m^2/p.wavelength_m;
w = p.waist_m*hypot(1,p.distance_m/zr);
dx = p.window_m/p.grid;
c = p.absorption+p.scattering;
fprintf('CHECK 100 m: Rayleigh %.2f m, beam 1/e2 radius %.2f mm, window ±%.1f mm (%.2f w), pitch %.1f um\n', ...
    zr,1e3*w,1e3*p.window_m/2,p.window_m/2/w,1e6*dx);
fprintf('CHECK Fresnel sampling: lambda_med*L/(N*dx^2) = %.2f (<=1 means transfer fn sampled; >1 means aliasing risk)\n', ...
    lam*p.distance_m/(p.grid*dx^2));
fprintf('CHECK fraction of Gaussian inside window square: %.4f\n',erf(sqrt(2)*p.window_m/2/w)^2);
fprintf('CHECK extinction exp(-cL) = %.3e (c = %.2f /m), unscattered fraction exp(-bL) = %.3e\n', ...
    exp(-c*p.distance_m),c,exp(-p.scattering*p.distance_m));
fprintf('CHECK mean scatterings per photon over L = bL = %.1f\n',p.scattering*p.distance_m);
r = uwld_run(p,[],0,false);
m = r.waves{1}.metrics;
fprintf('CHECK run: ballistic 3 mm %.3e W, scatter 3 mm %.3e W, joint %.3e W; window ballistic %.3e W, halo %.3e W\n', ...
    m.aperture1_ballistic_w(1),m.aperture1_scatter_w(1),m.aperture1_joint_w(1), ...
    sum(r.waves{1}.ballistic_map_w(:,:,1),'all'),sum(r.scattering.map_w,'all'));
fprintf('CHECK analytic ballistic in 3 mm: %.3e W\n',r.analytic_ballistic_w(1));
end
