function result = uwld_scenario_scan(options)
% 多场景链路预算扫描：4种水质 × 2孔径 × 距离1-15m
% options 字段（均可选）：
%   dist_range   [min max step] m，默认 [1 15 0.5]
%   P_tx_W       发射功率数组，默认 [1e-3 10e-3 100e-3]
%   apertures_m  接收孔径半径数组，默认 [0.55e-3 3e-3]
%   water_set    水体预设名称列表或'all'
if nargin < 1, options = struct(); end

dr = getf(options, 'dist_range', [1 15 0.5]);
dist_m = dr(1) : dr(3) : dr(2);
P_list = getf(options, 'P_tx_W', [1e-3 10e-3 100e-3 1.0]);
r_list = getf(options, 'apertures_m', [0.55e-3 3e-3]);

presets = uwld_water_presets();
water_names = getf(options, 'water_set', 'all');
if ischar(water_names) && strcmp(water_names,'all')
    sel = presets;
else
    mask = ismember({presets.name}, water_names);
    sel = presets(mask);
end

lambda = 532e-9;
n_water = 1.333;
w0 = 0.8e-3;
zR = pi * w0^2 / lambda * n_water;
w = @(z) w0 * sqrt(1 + (z/zR).^2);

R_det = 0.30;
coupling = 0.80;
sigma_n = 2e-6;
fec_hard = 3.8e-3;

% BER函数
ber_fn = @(I) 0.5 * erfc(I ./ (2*sqrt(2)*sigma_n));

Nw = numel(sel);
Nr = numel(r_list);
Nd = numel(dist_m);
Np = numel(P_list);

% 结构体数组存结果
result.dist_m = dist_m;
result.water = sel;
result.apertures_m = r_list;
result.P_tx_W = P_list;
result.fec_hard = fec_hard;
% BER: [Nw x Nr x Nd x Np]
result.ber = nan(Nw, Nr, Nd, Np);
result.P_rx_W = nan(Nw, Nr, Nd, Np);
% 最大可达距离（BER < FEC 门限，最大功率）
result.max_range_m = nan(Nw, Nr);

for wi = 1:Nw
    c_ext = sel(wi).absorption + sel(wi).scattering;
    for ri = 1:Nr
        r_rx = r_list(ri);
        max_d = 0;
        for di = 1:Nd
            z = dist_m(di);
            wz = w(z);
            eta_ap = 1 - exp(-2*r_rx^2/wz^2);
            att = exp(-c_ext * z);
            for pi_ = 1:Np
                P_rx = P_list(pi_) * eta_ap * att;
                I_d = R_det * coupling * P_rx;
                b = ber_fn(I_d);
                result.ber(wi,ri,di,pi_) = b;
                result.P_rx_W(wi,ri,di,pi_) = P_rx;
                if b < fec_hard && dist_m(di) > max_d
                    max_d = dist_m(di);
                end
            end
        end
        result.max_range_m(wi,ri) = max_d;
    end
end

result.water_names = {sel.name};
result.aperture_mm = r_list * 1e3;
end

function v = getf(s, f, def)
if isfield(s, f), v = s.(f); else, v = def; end
end
