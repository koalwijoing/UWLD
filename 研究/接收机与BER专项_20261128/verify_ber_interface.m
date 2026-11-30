function verify_ber_interface
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)),'-begin');

power = 4.1e-6;
baseline=.5*erfc(.3*.8*power/(2*sqrt(2)*2e-6));
tp = struct('distance_m',10,'wavelength_m',532e-9,'water_index',1.333, ...
    'chi_t',0,'epsilon',1e-6,'omega',-3,'aperture_m',.003, ...
    'power_on_w',power,'sigma_a',2e-6,'responsivity',.30,'coupling',.80);
new = uwld_turbulence_stats(tp);
old = rmfield(tp,'power_on_w');
old.power_w = power/2;
legacy = uwld_turbulence_stats(old);
assert(abs(new.ber_no_fading-baseline)<1e-14 && isequal(new.ber_no_fading,legacy.ber_no_fading));
assert(new.power_on_w==power && new.power_bit_average_w==power/2);

options = struct('power_reference','on');
compare = uwld_ber_mitigation(power,2e-6,options);
assert(compare.baseline_ber==new.ber_no_fading && numel(compare.methods)==5);
assert(isnan(compare.bers(3)));
options.aperture_power_on_W = [power power];
assert(uwld_ber_mitigation(power,2e-6,options).bers(3)==new.ber_no_fading);
options.h_avg = .5;
try
    uwld_ber_mitigation(power,2e-6,options);
    error('BERAudit:Uncaught','重复施加衰减未被识别。');
catch err
    assert(~strcmp(err.identifier,'BERAudit:Uncaught'));
end

c = uwld_receiver_settings(struct('noise_model','physical','thermal_density_a_sqrt_hz',9e-10, ...
    'noise_bandwidth_hz',8e5,'background_power_w',2e-5,'apd_gain',2,'apd_excess_factor',2));
rows=table("fixed",.003,power,1,1,.04,true,'VariableNames', ...
    {'method','radius_m','power_w','seed','frame','time_s','included'});
conditional=uwld_ook(rows,.001,struct('receiver',c));
physical=uwld_ook_midpoint_ber(c,power);
assert(abs(conditional.rows.conditional_ber-physical)<1e-14);
tp.receiver=c;
assert(uwld_turbulence_stats(tp).ber_no_fading==physical);
options=struct('receiver',c,'dist_range',[10 10 .5]);
scan=uwld_scenario_scan(options);
assert(strcmp(scan.receiver.noise_model,'physical'));
assert(abs(uwld_ook_midpoint_ber(c,scan.required_rx_on_w)-scan.fec_hard)<1e-10);
assert(max(abs(scan.ber(:)-uwld_ook_midpoint_ber(c,scan.P_rx_W(:))))<1e-14);
fprintf('PASS power convention across analytic tools, physical-noise propagation, broad aperture gate\n');

fig=uwld_app('off');
cleanup=onCleanup(@() delete(fig));
w=@(t) findall(fig,'Tag',t);
nav=w('uwld_nav_analysis');
nav.ButtonPushedFcn(nav,[]);
analysis=w('uwld_analysis_tab');
tab=findall(analysis,'Type','uitab','Title','湍流统计');
tab.Parent.SelectedTab=tab;
assert(contains(w('uwld_turb_on_power').Tooltip,'时间平均'));
calc=findall(tab,'Type','uibutton','Text','▶ 计算湍流统计');
calc.ButtonPushedFcn(calc,[]);
assert(any(contains(string(get_summary(tab).Value),'比特平均 2.05 µW')));
noise=w('uwld_param_noise_model');
noise.Value='physical';
noise.ValueChangedFcn(noise,[]);
assert(strcmp(w('uwld_t_sig').Enable,'off'));
calc.ButtonPushedFcn(calc,[]);
assert(any(contains(string(get_summary(tab).Value),'物理噪声')));
exportapp(fig,fullfile(out,'湍流统计口径.png'));
tab=findall(analysis,'Type','uitab','Title','BER 方案');
tab.Parent.SelectedTab=tab;
calc=findall(tab,'Type','uibutton','Text','▶ 计算所有方案');
calc.ButtonPushedFcn(calc,[]);
data=w('uwld_ber_results').Data;
assert(size(data,1)==5 && strcmp(data{3,2},'待积分'));
assert(~any(contains(string(data(:,1)),'PPM') | contains(string(data(:,1)),'自适应')));
fprintf('PASS R2025a current UI explicit on-level and physical mode, no unlabeled estimates\n');
end

function summary=get_summary(tab)
summary=findall(tab,'Type','uitextarea');
assert(isscalar(summary));
end
