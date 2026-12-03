function runs = uwld_run(p, progress, levels, force)
% MATLAB port of simulation_gui/physics.py and 6D's coordinate mapping.
% Pixel values are power in W, image order is rows=y and columns=x.
if nargin < 2 || isempty(progress)
    progress = @(~,~) [];
end
if nargin < 3
    levels = p.subharmonic_levels;
end
if nargin < 4, force = false; end
validateattributes(force,{'logical'},{'scalar'},'uwld_run','force')
run_start = tic;
geometry = uwld_turbulence_geometry(p);
p.anisotropy_ratio = geometry.ratio;
p.eddy_tilt_deg = geometry.tilt_deg;
p.eddy_azimuth_deg = geometry.azimuth_deg;
p.eddy_transverse_scale = geometry.transverse_scale;
p.spectrum_normalization = geometry.normalization;
p.spectral_cell_sampling = geometry.sampling;
[halo_motion,truth_reference] = uwld_camera_model(p);
p.halo_motion = char(halo_motion);
p.truth_reference = char(truth_reference);
check_config(p, levels)
uwld_receiver_settings(p);
uwld_link_settings(p);
source_version = uwld_version_stamp();
preview = strcmp(p.mode,'preview');
if preview
    p.frames = 1;
    p.wave_count = 1;
    levels = 0;
elseif ~p.turbulence
    p.wave_count = 1;
    levels = 0;
end

n = p.grid;
dx = p.window_m/n;
nodes = ((0:n-1) - n/2)*dx;
centers = nodes + dx/2;
edges = [nodes, n/2*dx];
radii = p.main_radius_m;
if p.dual
    radii(2) = p.comparison_radius_m;
end
apertures = zeros(n*n,numel(radii));
for j = 1:numel(radii)
    mask = circle_weights(nodes,dx,radii(j));
    apertures(:,j) = mask(:);
end
b = p.scattering * p.mie;
factor = exp(-(p.absorption + b)*p.distance_m);
rayleigh = pi*p.water_index*p.waist_m^2/p.wavelength_m;
gaussian_radius_m = p.waist_m*hypot(1,p.distance_m/rayleigh);
analytic_w = p.input_w*factor*(-expm1(-2*(radii/gaussian_radius_m).^2));
launch_samples = uwld_source_pointing(p,0);
center_m = launch_samples(1,1:2)+p.distance_m*tan(launch_samples(1,3:4));
if any(center_m~=0)
    offset = hypot(center_m(1),center_m(2));
    radial_density = @(radial) 4*radial/gaussian_radius_m^2 .* ...
        exp(-2*((radial-offset)/gaussian_radius_m).^2).* ...
        besseli(0,4*radial*offset/gaussian_radius_m^2,1);
    analytic_w = p.input_w*factor*arrayfun(@(radius) integral(radial_density,0,radius),radii);
end
scatter_config = p;
if preview, scatter_config.mie = false; end
scatter_start = tic;
calculate_scatter = @() uwld_scatter(scatter_config,nodes,@(f,m) progress(0.4*f,m));
if ~preview && b>0
    [s,scatter_hit] = uwld_cache('scatter',scatter_config,force,calculate_scatter);
    if scatter_hit, progress(0.4,'Mie 散射 · 本地缓存'); end
else
    s = calculate_scatter();
    scatter_hit = false;
end
scatter_elapsed_s = toc(scatter_start);
if halo_motion=="comoving"
    s.halo_origin_m = center_m;
    centered_disks = arrayfun(@(radius) uwld_disk_cells(centers,edges,dx,radius,[0 0]),radii);
end
time_s = (0:p.frames-1)'/p.fps;
seeds = p.wave_seed+(0:p.wave_count-1);
if preview
    [xx,yy] = meshgrid(nodes);
    clean = 2*p.input_w/(pi*gaussian_radius_m^2) ...
        *exp(-2*((xx-center_m(1)).^2+(yy-center_m(2)).^2)/gaussian_radius_m^2)*dx^2;
end
runs = cell(1,numel(levels));
for k = 1:numel(levels)
    p.subharmonic_levels = levels(k);
    series = cell(1,numel(seeds));
    waves = cell(1,numel(seeds));
    spectrum = [];
    wave_hits = false(size(seeds));
    wave_elapsed_s = zeros(size(seeds));
    for j = 1:numel(seeds)
        pp = p;
        pp.wave_seed = seeds(j);
        offset = ((k-1)*numel(seeds)+j-1)/(numel(levels)*numel(seeds));
        span = 1/(numel(levels)*numel(seeds));
        if preview
            raw = clean;
        else
            wave_start = tic;
            calculate_wave = @() uwld_wave(pp,@(f,m) progress(.4+.56*(offset+span*f),m));
            if pp.turbulence
                [w,wave_hits(j)] = uwld_cache('wave',pp,force,calculate_wave);
                if wave_hits(j)
                    progress(.4+.56*(offset+span),sprintf('波动种子 %d · 本地缓存',seeds(j)));
                end
            else
                w = calculate_wave();
            end
            wave_elapsed_s(j) = toc(wave_start);
            raw = w.power_w;
            spectrum = w.spectrum_parameters;
        end
        ballot = reshape(raw,n*n,[])'*apertures*factor;
        if preview
            ballot = analytic_w;
        end
        ballistic = align_wave(raw)*factor;
        scatter_w = repmat(s.aperture_w,p.frames,1);
        if halo_motion=="comoving"
            joint = ballistic;
            field = struct('parameters',p,'x_m',centers,'scattering',s, ...
                'waves',{{struct('ballistic_map_w',ballistic)}});
            halo_shift = zeros(p.frames,2);
            halo_retained = ones(p.frames,1);
            for f = 1:p.frames
                [halo,info] = uwld_halo_frame(field,1,f);
                joint(:,:,f) = ballistic(:,:,f)+halo;
                halo_shift(f,:) = info.shift_m;
                halo_retained(f) = info.retained_fraction;
                for a = 1:numel(radii)
                    disk = centered_disks(a);
                    scatter_w(f,a) = sum(disk.weight.*halo(disk.index));
                end
            end
        else
            joint = ballistic+s.map_w;
        end
        [centroid, width] = spot_moments(joint,centers);
        joint_w = ballot + scatter_w;
        mean_power = mean(joint_w,1);
        sd_power = std(joint_w-joint_w(1,:),1,1);
        si_power = zeros(size(mean_power));
        valid = mean_power>0;
        si_power(valid) = (sd_power(valid)./mean_power(valid)).^2;
        delta_center = centroid-mean(centroid,1);
        data = table(repmat(seeds(j),p.frames,1), (0:p.frames-1)',time_s, ...
            centroid(:,1),centroid(:,2),width(:,1),width(:,2), ...
            'VariableNames',{'seed','frame','time_s','center_x_m','center_y_m','width_x_m','width_y_m'});
        if truth_reference=="ballistic"
            ballistic_center = spot_moments(ballistic,centers);
            data.ballistic_center_x_m = ballistic_center(:,1);
            data.ballistic_center_y_m = ballistic_center(:,2);
        end
        if halo_motion=="comoving"
            data.halo_shift_x_m = halo_shift(:,1);
            data.halo_shift_y_m = halo_shift(:,2);
            data.halo_kept_fraction = halo_retained;
        end
        for a = 1:numel(radii)
            data.("aperture"+a+"_ballistic_w") = ballot(:,a);
            data.("aperture"+a+"_scatter_w") = scatter_w(:,a);
            data.("aperture"+a+"_joint_w") = joint_w(:,a);
        end
        series{j} = struct('seed',seeds(j),'mean_w',mean_power,'sd_w',sd_power, ...
            'scintillation',si_power,'centroid_rms_m',sqrt(mean(sum(delta_center.^2,2))), ...
            'mean_width_m',mean(width,1),'max_unattenuated_power_error_rel', ...
            max(abs(sum(raw,[1,2])./p.input_w-1),[],'all'));
        waves{j} = struct('ballistic_map_w',ballistic,'metrics',data);
    end
    runs{k} = struct('parameters',p,'aperture_radii_m',radii,'time_s',time_s, ...
        'x_m',centers,'edges_m',edges,'extinction_factor',factor,'scattering',s, ...
        'gaussian_radius_m',gaussian_radius_m,'analytic_ballistic_w',analytic_w, ...
        'wave_seeds',seeds,'active_spectrum_parameters',spectrum,'source_version',source_version, ...
        'series',{series},'waves',{waves},'execution',struct( ...
        'scatter_cache_hit',scatter_hit,'wave_cache_hits',wave_hits, ...
        'scatter_elapsed_s',scatter_elapsed_s,'wave_elapsed_s',wave_elapsed_s));
end
elapsed_s = toc(run_start);
for k = 1:numel(runs), runs{k}.execution.elapsed_s = elapsed_s; end
progress(1,'计算完成');
if numel(runs)==1
    runs = runs{1};
end
end

function check_config(p,levels)
limits = {
    'wavelength_m',200e-9,2000e-9; 'input_w',1e-9,1000; 'waist_m',1e-5,.1;
    'distance_m',.01,1000; 'water_index',1,2;
    'absorption',0,20; 'scattering',0,20; 'chi_t',0,.01;
    'epsilon',1e-12,1; 'nu',1e-10,.01; 'omega',-5,-1e-4;
    'vx_m_s',-1,1; 'vy_m_s',-1,1; 'diameter_m',1e-8,50e-6;
    'particle_n',1,3; 'particle_k',0,.2; 'main_radius_m',1e-5,.1;
    'comparison_radius_m',1e-5,.1; 'fov_deg',.01,89.99;
    'window_m',.002,2; 'fps',1,120;
    'frames',1,1000; 'wave_count',1,8; 'mc_count',1,8;
    'wave_seed',0,2147483638; 'mc_seed',0,2147483638; 'packets',256,2000000;
    'directions',1,1024; 'grid',48,576};
for i = 1:size(limits,1)
    key = limits{i,1};
    validateattributes(p.(key),{'numeric'}, ...
        {'real','scalar','finite','>=',limits{i,2},'<=',limits{i,3}},'uwld_run',key)
end
for key = {'frames','wave_count','mc_count','wave_seed','mc_seed','packets','directions','grid'}
    validateattributes(p.(key{1}),{'numeric'},{'integer'},'uwld_run',key{1});
end
assert(mod(p.grid,48)==0 && ismember(p.layers,[20 40 80 160]), ...
    '网格须为 48 的整数倍，层数须为 20、40、80 或 160。');
assert(all(ismember(levels,[0 3 6])) && ~isempty(levels),'子谐波级数须为 0、3 或 6。');
assert(ismember(string(p.mode),["physics","preview"]) && ...
    ismember(string(p.velocity_mode),["profile","uniform"]) && ...
    ismember(string(p.turbulence_spectrum),["nikishov","kolmogorov","von_karman"]) && ...
    ismember(string(p.display),["half","native"]),'仿真模式、速度、谱型或显示网格无效。');
for key = {'turbulence','mie','dual','nee'}
    validateattributes(p.(key{1}),{'logical'},{'scalar'},'uwld_run',key{1});
end
if strcmp(p.mode,'physics') && p.turbulence && any(levels>0)
    assert(p.layers==160,'3 或 6 级子谐波要求 160 层。');
end
assert(numel(levels)==1 || (strcmp(p.mode,'physics') && p.turbulence && p.layers==160), ...
    '三模式对照要求物理仿真、开启湍流并采用 160 层。');
dx = p.window_m/p.grid;
max_radius = p.main_radius_m;
if p.dual
    max_radius = max(max_radius,p.comparison_radius_m);
end
assert(max_radius+dx/sqrt(2)<p.window_m/2,'接收圆孔及其像素边界须完整位于计算窗口内。');
if strcmp(p.mode,'physics')
    assert(dx<=p.waist_m/2 && p.waist_m/2<=p.window_m/4, ...
        '发射束腰采样不足或窗口过窄。请调整网格、窗口或束腰。');
    % 接收面的衍射束半径与发射端一样不得超过半窗口，否则光斑在 FFT 周期窗口内回绕。
    beam_m = p.waist_m*hypot(1,p.distance_m*p.wavelength_m/(pi*p.water_index*p.waist_m^2));
    assert(beam_m<=p.window_m/2,'UWLD:BeamWindow', ...
        '接收面高斯束半径 %.4g mm 超过半窗口 %.4g mm，光斑会在计算窗口内回绕。请加大窗口或束腰。', ...
        beam_m*1e3,p.window_m/2*1e3);
    bytes = p.grid^2*p.frames*(p.wave_count*numel(levels)+4)*8;
    assert(bytes<=2*1024^3,'本次光斑阵列预计超过 2 GiB。请减小帧数、网格或种子数。');
end
end

function aligned = align_wave(field)
horizontal = (field+circshift(field,-1,2))/2;
aligned = (horizontal+circshift(horizontal,-1,1))/2;
end

function [center,width] = spot_moments(power,x)
mx = reshape(sum(power,1),numel(x),[])';
my = reshape(sum(power,2),numel(x),[])';
mass = sum(mx,2);
center = [mx*x(:),my*x(:)]./mass;
variance = [mx*(x(:).^2),my*(x(:).^2)]./mass-center.^2;
width = 2*sqrt(max(variance,0));
end

function weights = circle_weights(axis_m,dx,r)
x = abs(axis_m(:)');
y = x';
far = (x+dx/2).^2+(y+dx/2).^2;
near = max(x-dx/2,0).^2+max(y-dx/2,0).^2;
weights = double(far<=r^2);
[i,j] = find(~weights & near<r^2);
sub = ((0.5:63.5)/64-0.5)*dx;
for boundary = 1:numel(i)
    xx = (axis_m(j(boundary))+sub).^2;
    yy = (axis_m(i(boundary))+sub').^2;
    weights(i(boundary),j(boundary)) = mean(xx+yy<=r^2,'all');
end
end

