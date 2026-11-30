function compare_directions
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
p = uwld_defaults();
p.grid = 96; p.frames = 60; p.layers = 20; p.subharmonic_levels = 0;
p.mie = false;
rows = cell(0,13);
runs = {'isotropic',1,90,0; 'tilt40_az0',3,40,0; ...
    'tilt90_az0',3,90,0; 'tilt90_az90',3,90,90};
for seed = 649101:649103
    p.wave_seed = seed;
    for j = 1:size(runs,1)
        [name,ratio,tilt,azimuth] = runs{j,:};
        p.anisotropy_ratio = ratio;
        p.eddy_tilt_deg = tilt;
        p.eddy_azimuth_deg = azimuth;
        r = uwld_run(p,[],0,true);
        m = r.waves{1}.metrics;
        s = r.series{1};
        rows(end+1,:) = {name,seed,ratio,tilt,azimuth, ...
            r.active_spectrum_parameters.geometry.projected_ratio, ...
            std(m.center_x_m,1)*1e3,std(m.center_y_m,1)*1e3, ...
            mean(m.width_x_m)*1e3,mean(m.width_y_m)*1e3,s.scintillation(1), ...
            s.scintillation(2),s.max_unattenuated_power_error_rel}; %#ok<AGROW>
    end
end
t = cell2table(rows,'VariableNames',{'condition','wave_seed','ratio','tilt_deg','azimuth_deg', ...
    'projected_ratio','center_sd_x_mm','center_sd_y_mm','mean_width_x_mm', ...
    'mean_width_y_mm','scintillation_main','scintillation_small','window_power_error'});
assert(height(t)==12 && all(t.window_power_error<1e-12));
writetable(t,fullfile(out,'方位角与光斑对照.csv'));
p.frames = 1;
r = uwld_run(p,[],0,true);
folder = uwld_export(r,out);
roundtrip = uwld_load_results(folder);
assert(isequal(r.active_spectrum_parameters.geometry, ...
    roundtrip{1}.active_spectrum_parameters.geometry));
assert(roundtrip{1}.parameters.eddy_azimuth_deg==90);
assert(roundtrip{1}.parameters.eddy_tilt_deg==90);
assert(roundtrip{1}.parameters.anisotropy_ratio==3);
fprintf('DIRECTION PASS %d paired summaries\n',height(t));
fprintf('EXPORT PASS %s\n',folder);
end
