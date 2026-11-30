function result = uwld_scenario_scan(options)
% 居中高斯弹道光链路预算。“1”电平的发射与接收光功率均以 W 表示。
% options 字段（均可选）：
%   dist_range   [min max step] m，默认 [1 15 0.5]
%   P_tx_W       发射功率数组，默认 [1e-3 10e-3 100e-3 1]
%   apertures_m  接收孔径半径数组，默认 [0.55e-3 3e-3]
%   water_set    水体预设名称列表或'all'
%   w0_m, responsivity, coupling, sigma_n, fec_threshold
if nargin < 1, options = struct(); end

dr = getf(options, 'dist_range', [1 15 0.5]);
validateattributes(dr, {'numeric'}, {'vector','numel',3,'real','finite','positive'});
assert(dr(2)>=dr(1), '最远距离应大于或等于起始距离。');
dist_m = dr(1) : dr(3) : dr(2);
P_list = getf(options, 'P_tx_W', [1e-3 10e-3 100e-3 1.0]);
r_list = getf(options, 'apertures_m', [0.55e-3 3e-3]);
validateattributes(P_list, {'numeric'}, {'nonempty','vector','real','finite','positive'});
validateattributes(r_list, {'numeric'}, {'nonempty','vector','real','finite','positive'});

presets = uwld_water_presets();
water_names = string(getf(options, 'water_set', 'all'));
if isscalar(water_names) && water_names == "all"
    sel = presets;
else
    mask = ismember({presets.name}, water_names);
    sel = presets(mask);
end
assert(~isempty(sel), '请至少选择一种有效水质。');

lambda = getf(options,'wavelength_m',532e-9);
n_water = getf(options,'water_index',1.333);
w0 = getf(options, 'w0_m', 0.8e-3);
cfg = uwld_receiver_settings(getf(options,'receiver',struct()));
R_det = getf(options, 'responsivity',cfg.responsivity_a_w);
coupling = getf(options, 'coupling',cfg.coupling);
sigma_n = getf(options, 'sigma_n',cfg.decision_noise_rms_a);
fec_hard = getf(options, 'fec_threshold', 3.8e-3);
validateattributes(w0, {'numeric'}, {'scalar','real','finite','positive'});
validateattributes(R_det, {'numeric'}, {'scalar','real','finite','positive'});
validateattributes(coupling, {'numeric'}, {'scalar','real','finite','positive','<=',1});
validateattributes(sigma_n, {'numeric'}, {'scalar','real','finite','positive'});
validateattributes(fec_hard, {'numeric'}, {'scalar','real','finite','positive','<=',0.5});
validateattributes(lambda,{'numeric'},{'scalar','real','finite','positive'});
validateattributes(n_water,{'numeric'},{'scalar','real','finite','positive'});
cfg.responsivity_a_w = R_det;
cfg.coupling = coupling;
cfg.decision_noise_rms_a = sigma_n;
receiver = uwld_receiver_settings(cfg);
zR = pi * w0^2 / lambda * n_water;
w_radius = w0 * sqrt(1 + (dist_m/zR).^2);

% BER函数
ber_fn = @(P_on) uwld_ook_midpoint_ber(receiver,P_on);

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
result.w0_m = w0;
result.responsivity = R_det;
result.coupling = coupling;
result.sigma_n = sigma_n;
result.receiver = receiver;
result.wavelength_m = lambda;
result.water_index = n_water;
[result.max_power_W,result.max_power_index] = max(P_list);
[~,result.largest_aperture_index] = max(r_list);
% BER: [Nw x Nr x Nd x Np]
result.ber = nan(Nw, Nr, Nd, Np);
result.P_rx_W = nan(Nw, Nr, Nd, Np);
result.min_P_tx_W = nan(Nw, Nr, Nd); % 达到未编码 BER 参考线所需的“1”电平发射功率
result.max_range_m = zeros(Nw, Nr); % 0 表示扫描范围内无满足条件的距离
rx_required_w = 2*sqrt(2)*sigma_n*erfcinv(2*fec_hard)/(R_det*coupling);
if strcmp(receiver.noise_model,'physical') && fec_hard<.5
    high_w = max(rx_required_w,1e-9);
    while ber_fn(high_w)>fec_hard
        high_w = high_w*2;
        assert(isfinite(high_w),'接收功率求解超出数值范围。');
    end
    rx_required_w = fzero(@(P) ber_fn(P)-fec_hard,[0,high_w], ...
        optimset('TolX',max(realmin,1e-12*high_w)));
end
result.required_rx_on_w = rx_required_w;

for wi = 1:Nw
    c_ext = sel(wi).absorption + sel(wi).scattering;
    att = exp(-c_ext * dist_m);
    for ri = 1:Nr
        eta_ap = -expm1(-2*(r_list(ri)./w_radius).^2);
        transmission = att .* eta_ap;
        P_rx = transmission(:) * P_list(:).';
        ber = ber_fn(P_rx);
        result.P_rx_W(wi,ri,:,:) = reshape(P_rx,1,1,Nd,Np);
        result.ber(wi,ri,:,:) = reshape(ber,1,1,Nd,Np);
        result.min_P_tx_W(wi,ri,:) = reshape(rx_required_w ./ transmission,1,1,Nd);
        result.max_range_m(wi,ri) = max([0 dist_m(ber(:,result.max_power_index)<fec_hard)]);
    end
end

result.water_names = {sel.name};
result.aperture_mm = r_list * 1e3;
end

function v = getf(s, f, def)
if isfield(s, f), v = s.(f); else, v = def; end
end
