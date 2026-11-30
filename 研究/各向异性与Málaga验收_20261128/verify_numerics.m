function verify_numerics
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
p = uwld_defaults();
p.grid = 48; p.frames = 3; p.layers = 160;
p.mie = false;
models = ["nikishov","kolmogorov","von_karman"];
baseline_count = 0;
for model = models
    p.turbulence_spectrum = char(model);
    for q = [0 3 6]
        p.subharmonic_levels = q;
        old = baseline_wave(p);
        now = uwld_wave(p);
        assert(isequal(old.power_w,now.power_w),'Default field changed.');
        if model=="nikishov"
            legacy = rmfield(p,{'anisotropy_ratio','eddy_tilt_deg','eddy_azimuth_deg'});
            assert(isequal(old.power_w,uwld_wave(legacy).power_w));
            parallel = p; parallel.anisotropy_ratio = 4; parallel.eddy_tilt_deg = 0;
            assert(isequal(old.power_w,uwld_wave(parallel).power_w));
        end
        baseline_count = baseline_count+1;
    end
end

p.turbulence_spectrum = 'nikishov';
p.anisotropy_ratio = 3;
p.eddy_tilt_deg = 45;
p.eddy_azimuth_deg = 32;
axis_result = uwld_turbulence_geometry(p);
assert(abs(axis_result.projected_ratio-sqrt(5))<2e-15);
a = uwld_wave(p);
b_config = p; b_config.eddy_azimuth_deg = p.eddy_azimuth_deg+180;
assert(isequal(a.power_w,uwld_wave(b_config).power_w));
b_config.eddy_azimuth_deg = p.eddy_azimuth_deg+90;
b = uwld_wave(b_config);
angle_delta = norm(a.power_w(:)-b.power_w(:))/norm(a.power_w(:));
assert(angle_delta>1e-5);
b_config = p; b_config.eddy_tilt_deg = 90;
c = uwld_wave(b_config);
tilt_delta = norm(a.power_w(:)-c.power_w(:))/norm(a.power_w(:));
assert(tilt_delta>1e-5);
power_error = max(abs([a.window_power_w;b.window_power_w;c.window_power_w]/p.input_w-1));
assert(power_error<1e-12);

bad = p; bad.eddy_tilt_deg = 91;
rejected = false;
try
    uwld_turbulence_geometry(bad);
catch
    rejected = true;
end
assert(rejected);

% 同一输入命中缓存。改变方位角后必须运行新的波动计算。
p.frames = 1;
[first,first_hit] = uwld_cache('wave',p,true,@() uwld_wave(p));
[same,same_hit] = uwld_cache('wave',p,false,@() error('Expected a cache hit.'));
assert(~first_hit && same_hit && isequal(first.power_w,same.power_w));
rotated = p; rotated.eddy_azimuth_deg = p.eddy_azimuth_deg + 19;
[different,~] = uwld_cache('wave',rotated,false,@() uwld_wave(rotated));
assert(different.spectrum_parameters.geometry.azimuth_deg==51);
assert(~isequal(different.power_w,first.power_w));
fprintf('WAVE PASS cases=%d power_error=%.3g azimuth_delta=%.6g tilt_delta=%.6g\n', ...
    baseline_count,power_error,angle_delta,tilt_delta);

% 原始生成式用 Gamma 阴影调制相干场，再加复高斯场。
rng(771203);
known_alpha = 6; known_beta = 4; coherent = .72;
x = randg(known_alpha,1200,1)/known_alpha;
shadow = randg(known_beta,1200,1)/known_beta;
scatter = sqrt((1-coherent)/2)*(randn(size(x))+1i*randn(size(x)));
h = x.*abs(sqrt(coherent*shadow)+scatter).^2;
fit = uwld_fit_malaga([h;0;0],8);
assert(fit.ks_malaga<.045 && fit.positive_count==1200 && fit.zero_fraction==2/1202);
measure = @(z) exp(uwld_malaga_distribution(z,known_alpha,known_beta,coherent));
assert(abs(integral(measure,0,Inf)-1)<2e-7);
assert(abs(integral(@(z) z.*measure(z),0,Inf)-1)<2e-7);
for xcheck = [.05 .5 1 3 10]
    expected = integral(measure,0,xcheck);
    actual = uwld_malaga_distribution(xcheck,known_alpha,known_beta,coherent,'cdf');
    assert(abs(expected-actual)<2e-8);
end
points = [.01 .3 1 2 12];
assert(isequal(uwld_malaga_distribution(points,6,1,.7), ...
    uwld_malaga_distribution(points,6,8,0)));
assert(abs(integral(@(z) exp(uwld_malaga_distribution(z,6,4,1)),0,Inf)-1)<2e-7);
expect_rejection(zeros(50,1),'UWLD:MalagaSamples');
expect_rejection(ones(50,1),'UWLD:MalagaConstant');
fprintf('MALAGA PASS synthetic n=%d KS=%.5f lognormal_KS=%.5f\n', ...
    fit.positive_count,fit.ks_malaga,fit.ks_lognormal);

source = fullfile(fileparts(out),'5m与10m同条件验证_20261127');
paths = dir(fullfile(source,'UWLD_*'));
rows = cell(0,12);
for k = 1:numel(paths)
    archived = uwld_load_results(fullfile(paths(k).folder,paths(k).name));
    r = archived{1};
    for j = 1:numel(r.wave_seeds)
        data = r.waves{j}.metrics;
        for ri = 1:numel(r.aperture_radii_m)
            measured = uwld_fit_malaga(data.(sprintf('aperture%d_joint_w',ri)));
            rows(end+1,:) = {r.parameters.distance_m,r.wave_seeds(j), ...
                1e3*r.aperture_radii_m(ri),measured.positive_count, ...
                measured.mean_positive_w,measured.empirical_scintillation, ...
                measured.alpha,measured.beta,measured.coherent_fraction, ...
                measured.ks_malaga,measured.ks_lognormal,measured.search_boundary}; %#ok<AGROW>
        end
    end
end
results = cell2table(rows,'VariableNames',{'distance_m','wave_seed','radius_mm','positive_frames', ...
    'mean_power_w','scintillation','alpha','beta','coherent_fraction','ks_malaga','ks_lognormal','bounded'});
assert(height(results)==12 && all(isfinite(results.ks_malaga)));
writetable(results,fullfile(out,'归档功率拟合.csv'));
diagnostics = struct('baseline_cases',baseline_count,'power_error',power_error, ...
    'azimuth_delta',angle_delta,'tilt_delta',tilt_delta,'synthetic_ks',fit.ks_malaga, ...
    'synthetic_lognormal_ks',fit.ks_lognormal,'archive_fits',height(results));
fid = fopen(fullfile(out,'验收指标.json'),'w','n','UTF-8');
fprintf(fid,'%s\n',jsonencode(diagnostics,'PrettyPrint',true));
fclose(fid);
fprintf('ARCHIVE PASS %d fits\n',height(results));
end

function expect_rejection(x,id)
try
    uwld_fit_malaga(x);
catch err
    assert(strcmp(err.identifier,id));
    return
end
error('Invalid sample was accepted.');
end
