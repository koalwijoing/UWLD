function result = uwld_turbulence_stats(params)
% 水下湍流统计：Nikishov 海水谱 Rytov 积分 → 闪烁指数 → 衰落分布 → 平均 BER。
% params 字段：
%   distance_m, wavelength_m, water_index, chi_t (K²/s), epsilon (m²/s³),
%   omega（温盐比，[-5, 0)），aperture_m（接收孔径半径 m），
%   power_on_w（逐帧“1”电平接收功率的时间均值 W），可选 receiver。
%   旧调用的 power_w 表示等概率 OOK 的比特平均接收功率。
%   turbulence_model: 'lognormal' | 'gamma_gamma' | 'auto'
%
% 2026-11-27 修订：原 C_n² 经验式 1e-8 ε^(−1/3) χT (−6.6+7.3/ω²) 来源无法核实，且在
% |ω|>1.05（含默认 ω=−3）时为负，被截断后结果等同无湍流，已删除。现改为：
%   σ_R²、σ_I²(D)：uwld_nikishov_scintillation（Nikishov 2000 谱 + 平面波弱起伏 Rytov 积分）
%   对数正态：σ_ln² = ln(1+σ_I²)，σ_I² 为孔径平均后的积分结果
%   Gamma-Gamma：Andrews & Phillips 平面波孔径平均扩展 Rytov 公式求 α、β，
%                输入的 σ_R² 取自 Nikishov 积分（原公式按 Kolmogorov 谱、零内尺度推导，属近似）
% 原“简化 Málaga”实为 Gamma-Gamma 加常数项，不是 Málaga 分布，已移除。
arguments
    params struct
end
model = 'auto';
if isfield(params,'turbulence_model') && ~isempty(params.turbulence_model)
    model = char(params.turbulence_model);
end
assert(any(strcmp(model,{'auto','lognormal','gamma_gamma'})), ...
    '未知或已移除的湍流模型：%s（支持 auto / lognormal / gamma_gamma）。', model);

s = uwld_nikishov_scintillation(params);
sigma_R2 = s.sigma_R2;
sigma_I2_rytov = s.sigma_I2;

% === 湍流强度分类（Andrews & Phillips：σ_R² < 1 弱起伏）===
if sigma_R2 < 1
    regime = '弱起伏';
    auto_model = 'lognormal';
elseif sigma_R2 < 25
    regime = '中到强起伏';
    auto_model = 'gamma_gamma';
else
    regime = '饱和区';
    auto_model = 'gamma_gamma';
end
if strcmp(model,'auto'), model = auto_model; end
if sigma_R2==0
    model = 'lognormal';
    regime = '无湍流';
end

% === 衰落分布参数 ===
k = 2*pi*params.water_index/params.wavelength_m;
D = 2*params.aperture_m;
d2 = k*D^2/(4*params.distance_m);
sR125 = sigma_R2^(6/5);
switch model
    case 'lognormal'
        sigma_I2 = sigma_I2_rytov;
        sigma_ln2 = log(1 + sigma_I2);
        dist_params = struct('type','lognormal','mu',-sigma_ln2/2,'sigma2',sigma_ln2);
    case 'gamma_gamma'
        sx2 = 0.49*sigma_R2 / (1 + 0.65*d2 + 1.11*sR125)^(7/6);
        sy2 = 0.51*sigma_R2 * (1 + 0.69*sR125)^(-5/6) / (1 + 0.90*d2 + 0.62*d2*sR125);
        alpha_gg = 1/(exp(sx2) - 1);
        beta_gg  = 1/(exp(sy2) - 1);
        sigma_I2 = 1/alpha_gg + 1/beta_gg + 1/(alpha_gg*beta_gg);
        dist_params = struct('type','gamma_gamma','alpha',alpha_gg,'beta',beta_gg);
end

% === 平均 BER（蒙特卡洛，h 归一化为 E[h]=1）===
N_mc = 100000;
rng_state = rng(42, 'twister');
h_samples = generate_fading(dist_params, N_mc);
rng(rng_state);
if isfield(params,'power_on_w')
    assert(~isfield(params,'power_w'),'请只提供一个接收功率口径。');
    power_on_w = params.power_on_w;
else
    power_on_w = 2*params.power_w;
end
validateattributes(power_on_w,{'numeric'},{'real','finite','scalar','nonnegative'});
config = struct();
if isfield(params,'receiver'), config = params.receiver; end
if isfield(params,'responsivity'), config.responsivity_a_w = params.responsivity; end
if isfield(params,'coupling'), config.coupling = params.coupling; end
if isfield(params,'sigma_a'), config.decision_noise_rms_a = params.sigma_a; end
receiver = uwld_receiver_settings(config);
avg_ber = mean(uwld_ook_midpoint_ber(receiver,power_on_w*h_samples));
ber_no_fading = uwld_ook_midpoint_ber(receiver,power_on_w);

result = struct();
result.spectrum = 'Nikishov 2000（A_T=1.863e-2, A_S=1.9e-4, A_TS=9.41e-3）';
if s.radial_average
    result.spectrum = 'Nikishov 2000 椭圆谱周向平均（圆孔、平面波参考）';
end
result.eta_m = s.eta_m;
result.C_n2 = s.C_n2_equiv;          % 等效 Kolmogorov C_n²，仅作量级对照
result.sigma_R2 = sigma_R2;
result.sigma_I2_rytov = sigma_I2_rytov;
result.sigma_I2 = sigma_I2;          % 所选衰落分布实际使用的闪烁指数
result.A_factor = sigma_I2_rytov / max(sigma_R2, realmin);
result.fresnel_m = s.fresnel_m;
result.regime = regime;
result.model = model;
result.rytov_valid = sigma_R2 < 1;
result.dist_params = dist_params;
result.avg_ber = avg_ber;
result.ber_no_fading = ber_no_fading;
result.ber_difference = avg_ber-ber_no_fading;
result.receiver = receiver;
result.power_on_w = power_on_w;
result.power_bit_average_w = power_on_w/2;
result.fading_samples = h_samples;
end

function h = generate_fading(dp, N)
switch dp.type
    case 'lognormal'
        h = exp(dp.mu + sqrt(dp.sigma2) * randn(N, 1));
    case 'gamma_gamma'
        h = (randg(dp.alpha, N, 1) / dp.alpha) .* (randg(dp.beta, N, 1) / dp.beta);
end
h = max(h, 0);
end
