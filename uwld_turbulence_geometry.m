function geometry = uwld_turbulence_geometry(p)
% 轴对称椭球。倾角从光轴 +z 量起，方位角从 +x 向 +y 量起。
defaults = uwld_defaults();
fields = {'anisotropy_ratio','eddy_tilt_deg','eddy_azimuth_deg','eddy_transverse_scale', ...
    'spectrum_normalization','spectral_cell_sampling'};
for j = 1:numel(fields)
    name = fields{j};
    if ~isfield(p,name), p.(name) = defaults.(name); end
end
validateattributes(p.anisotropy_ratio,{'numeric'}, ...
    {'real','scalar','finite','positive'},mfilename,'各向异性轴比');
validateattributes(p.eddy_tilt_deg,{'numeric'}, ...
    {'real','scalar','finite','>=',0,'<=',90},mfilename,'涡旋轴倾角');
validateattributes(p.eddy_azimuth_deg,{'numeric'}, ...
    {'real','scalar','finite'},mfilename,'横截面方位角');
ratio = double(p.anisotropy_ratio);
tilt = double(p.eddy_tilt_deg);
validateattributes(p.eddy_transverse_scale,{'numeric'}, ...
    {'real','scalar','finite','positive'},mfilename,'椭球横轴尺度');
scale = double(p.eddy_transverse_scale);
normalization = validatestring(p.spectrum_normalization,{'screen','volume'});
sampling = validatestring(p.spectral_cell_sampling,{'center','area'});
projected = hypot(cosd(tilt),ratio*sind(tilt));
if ratio == 1 || tilt == 0, projected = 1; end
if strcmp(normalization,'volume')
    multiplier = scale^3*ratio;
else
    multiplier = scale^2*projected;
end
validateattributes(multiplier,{'numeric'},{'finite','positive'});
geometry = struct('model','axisymmetric_ellipsoid_kz0', ...
    'ratio',ratio,'tilt_deg',tilt,'azimuth_deg',mod(double(p.eddy_azimuth_deg),180), ...
    'projected_ratio',projected,'transverse_scale',scale,'normalization',normalization, ...
    'sampling',sampling,'psd_multiplier',multiplier);
end
