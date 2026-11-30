function d = uwld_derived_channel(p)
% 几何量与各向同性 Nikishov 平面波参考，供仿真前和归档诊断。
g = uwld_turbulence_geometry(p);
rayleigh = pi*p.water_index*p.waist_m^2/p.wavelength_m;
beam = p.waist_m*hypot(1,p.distance_m/rayleigh);
d = struct('beam_radius_m',beam,'aperture_to_beam',p.main_radius_m/beam, ...
    'kolmogorov_m',(p.nu^3/p.epsilon)^.25,'projected_ratio',g.projected_ratio, ...
    'normalized_psd_multiplier',g.psd_multiplier,'reference_rytov',0, ...
    'reference_scintillation',0,'reference_coherence_m',Inf);
if ~p.turbulence || p.chi_t==0, return; end
p.aperture_m = p.main_radius_m;
s = uwld_nikishov_scintillation(p);
d.reference_rytov = s.sigma_R2;
d.reference_scintillation = s.sigma_I2;
k = logspace(-8,6,8193);
n = k.*s.phi_n(k);
scale = 8*pi^2*(2*pi/p.wavelength_m)^2*p.distance_m;
if structure(1)>2
    d.reference_coherence_m = fzero(@(rho) structure(rho)-2,[0 1]);
end

    function v = structure(rho)
        t = rho*k;
        small = t<1e-3;
        kernel = 1-besselj(0,t);
        t2 = t(small).^2;
        kernel(small) = t2/4.*(1-t2/16+t2.^2/576);
        v = scale*trapz(k,n.*kernel);
    end
end
