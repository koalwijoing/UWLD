function [on_a,sigma_off_a,sigma_on_a,components] = uwld_receiver_noise(c,on_w)
% 模拟判决点的输出等效光电流，背景与暗电流的直流分量被扣除。
% 带宽是判决点单边等效噪声带宽，热噪声密度为 APD 增益之后。
primary = c.responsivity_a_w*c.coupling*on_w;
if strcmp(c.noise_model,'equivalent')
    on_a = primary;
    sigma_off_a = c.decision_noise_rms_a;
    sigma_on_a = sigma_off_a;
    components = struct('equivalent_a2',sigma_off_a^2);
    return
end
gain = c.apd_gain;
on_a = gain*primary;
shot_scale = 2*1.602176634e-19*c.noise_bandwidth_hz*gain^2*c.apd_excess_factor;
background = c.responsivity_a_w*c.coupling*c.background_power_w;
components = struct('background_a2',shot_scale*background, ...
    'dark_a2',shot_scale*c.dark_current_a, ...
    'thermal_a2',c.noise_bandwidth_hz*c.thermal_density_a_sqrt_hz^2, ...
    'signal_a2',shot_scale*primary);
off_variance = components.background_a2+components.dark_a2+components.thermal_a2;
sigma_off_a = sqrt(off_variance);
sigma_on_a = sqrt(off_variance+components.signal_a2);
end
