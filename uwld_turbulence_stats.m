function result = uwld_turbulence_stats(params)
% 水下湍流统计模型：Rytov方差、闪烁指数、衰落分布、平均BER。
% params 字段：
%   distance_m, wavelength_m, water_index, chi_t, epsilon, omega,
%   power_w (接收光功率 W), sigma_a (判决噪声 A),
%   responsivity (A/W), coupling, aperture_m (接收孔径半径 m)
%   turbulence_model: 'lognormal' | 'gamma_gamma' | 'malaga' | 'auto'

arguments
    params struct
end
lambda = params.wavelength_m;
L = params.distance_m;
n = params.water_index;
k = 2*pi*n / lambda;  % 水中波数

% === Rytov 方差（水下光学湍流）===
% 基于 Nikishov 2000 & Korotkova 2012 的简化模型
chi_t = params.chi_t;       % 温度耗散率 K²/s
eps = params.epsilon;        % 动能耗散率 m²/s³
omega = params.omega;        % 温盐贡献比（-5 ~ 0）

% 折射率结构参数（水下版本）
% C_n² ≈ 10^-8 ε^(-1/3) χ_t (−6.6 + 7.3/ω²) for seawater at 532nm
w_abs = abs(omega);
if w_abs < 0.1, w_abs = 0.1; end
C_n2_raw = 1e-8 * eps^(-1/3) * chi_t * (-6.6 + 7.3/w_abs^2);
% 注意：该经验式在 |ω| > 1.05 时为负（含默认 ω=−3），此时被截断为 1e-18，
% 湍流结果退化为“无湍流”。公式来源未核实，需按文献 C_n² 关系替换后再用于定量结论。
cn2_clamped = C_n2_raw < 1e-18;
C_n2 = max(C_n2_raw, 1e-18);

% Rytov 方差（平面波近似）
sigma_R2 = 1.23 * C_n2 * k^(7/6) * L^(11/6);

% 孔径平均因子
D = 2 * params.aperture_m;  % 孔径直径
rho_F = sqrt(L / k);       % 菲涅尔尺度
kappa = (k * D^2 / (4*L));
if kappa > 0.01
    A_factor = 1 / (1 + 1.062 * kappa);  % Churnside 1991 简化
else
    A_factor = 1;  % 点接收机
end
sigma_I2 = sigma_R2 * A_factor;  % 有效闪烁指数

% === 湍流强度分类 ===
if sigma_R2 < 0.3
    regime = '弱湍流';
    auto_model = 'lognormal';
elseif sigma_R2 < 5
    regime = '中等湍流';
    auto_model = 'gamma_gamma';
else
    regime = '强湍流';
    auto_model = 'gamma_gamma';
end

model = params.turbulence_model;
if strcmp(model, 'auto'), model = auto_model; end

% === 衰落分布参数 ===
switch model
    case 'lognormal'
        % I ~ LogNormal(μ, σ²), E[I]=1, σ_ln² = ln(1+σ_I²)
        sigma_ln2 = log(1 + sigma_I2);
        mu_ln = -sigma_ln2 / 2;
        dist_params = struct('type','lognormal','mu',mu_ln,'sigma2',sigma_ln2);

    case 'gamma_gamma'
        % α, β 参数 (Andrews & Phillips 2005)
        alpha_gg = 1 / (exp(0.49*sigma_R2 / (1+1.11*sigma_R2^(6/5))^(7/6)) - 1);
        beta_gg  = 1 / (exp(0.51*sigma_R2*A_factor / (1+0.69*sigma_R2^(6/5))^(5/6)) - 1);
        dist_params = struct('type','gamma_gamma','alpha',alpha_gg,'beta',beta_gg);

    case 'malaga'
        % Málaga 统一模型简化参数
        alpha_m = 1 / (exp(0.49*sigma_R2 / (1+1.11*sigma_R2^(6/5))^(7/6)) - 1);
        beta_m  = max(1, round(1 / (exp(0.51*sigma_R2*A_factor / (1+0.69*sigma_R2^(6/5))^(5/6)) - 1)));
        g_m = max(0.01, 1 - 1/(1+sigma_I2));
        dist_params = struct('type','malaga','alpha',alpha_m,'beta',beta_m,'g',g_m);

    otherwise
        error('未知湍流模型：%s', model);
end

% === 平均 BER 计算（蒙特卡洛积分）===
N_mc = 100000;
rng_state = rng(42, 'twister');
h_samples = generate_fading(dist_params, N_mc);
rng(rng_state);

P_rx = params.power_w;
R_d = params.responsivity;
eta = params.coupling;
sigma_n = params.sigma_a;

% OOK 条件 BER = 0.5·erfc(I_d / (2√2·σ))
I_on = R_d * eta * 2 * P_rx .* h_samples;  % 发 1 时电流
ber_cond = 0.5 * erfc(I_on / (2*sqrt(2)*sigma_n));
avg_ber = mean(ber_cond);

% 无衰落参考
ber_no_fading = 0.5 * erfc(R_d * eta * 2 * P_rx / (2*sqrt(2)*sigma_n));

% === 输出 ===
result = struct();
result.C_n2 = C_n2;
result.C_n2_raw = C_n2_raw;
result.cn2_clamped = cn2_clamped;
result.sigma_R2 = sigma_R2;
result.sigma_I2 = sigma_I2;
result.A_factor = A_factor;
result.fresnel_m = rho_F;
result.regime = regime;
result.model = model;
result.dist_params = dist_params;
result.avg_ber = avg_ber;
result.ber_no_fading = ber_no_fading;
result.ber_penalty_dB = -10*log10(ber_no_fading / max(avg_ber, 1e-15));
result.fading_samples = h_samples;
end

function h = generate_fading(dp, N)
switch dp.type
    case 'lognormal'
        h = exp(dp.mu + sqrt(dp.sigma2) * randn(N, 1));
    case 'gamma_gamma'
        % h = X·Y, X~Gamma(α,1/α), Y~Gamma(β,1/β)
        X = randg(dp.alpha, N, 1) / dp.alpha;
        Y = randg(dp.beta, N, 1) / dp.beta;
        h = X .* Y;
    case 'malaga'
        % 简化 Málaga：近似为 Gamma-Gamma
        X = randg(dp.alpha, N, 1) / dp.alpha;
        Y = randg(dp.beta, N, 1) / dp.beta;
        h = dp.g * X .* Y + (1-dp.g);
    otherwise
        h = ones(N, 1);
end
h = max(h, 0);
end
