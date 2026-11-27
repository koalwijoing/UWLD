function result = uwld_ber_mitigation(P_rx_W, sigma_n, options)
% 评估各种 BER 降低方案的效果。
% 输入：
%   P_rx_W   接收光功率 (W)
%   sigma_n  判决噪声 RMS (A)
%   options  可选字段
%     .responsivity   响应度 A/W (默认 0.30)
%     .coupling       耦合效率 (默认 0.80)
%     .h_avg          平均信道增益 (默认 1.0)
%
% 对比以下方案：
%   1. 基准 OOK（无编码，无优化）
%   2. LDPC 编码（7% 开销，硬判决 FEC 门限 3.8e-3）
%   3. 加大孔径（3 mm → 20 mm，+16.5 dB）
%   4. 自适应阈值 OOK
%   5. PPM 调制（L=4）
%   6. 增大发射功率 ×10 / ×100
%   7. 均衡（仅标注可行性）

if nargin < 3, options = struct(); end
R  = getfield_default(options, 'responsivity', 0.30);  % A/W
eta = getfield_default(options, 'coupling',   0.80);
h   = getfield_default(options, 'h_avg',      1.0);

% 通用 erfc-BER 函数
ber_ook = @(P) 0.5 * erfc(R * eta * 2 * P * h / (2*sqrt(2)*sigma_n));

% 1. 基准
ber0 = ber_ook(P_rx_W);

% 2. LDPC 7% 开销：前向纠错，要求原始 BER < 3.8e-3
fec_threshold = 3.8e-3;
ldpc_viable = ber0 < fec_threshold;
ber_ldpc = P_rx_W * 0;  % 如果进 FEC 门限可纠正到 ~1e-15
if ldpc_viable
    ber_ldpc = 1e-15;  % 实践中近似无误
end

% 3. 加大孔径：孔径面积增益（从 3 mm 到 20 mm，面积比 ≈ 44.4×）
area_gain = (20e-3 / 3e-3)^2;  % 功率增益倍数
ber_lenseaperture = ber_ook(P_rx_W * area_gain);

% 4. 自适应阈值：当信道 h 已知时，最优阈值 = I_on/2（已是最优），
%    但配合估计噪声自适应调整 → 在低 SNR 下约改善 1~2 dB
%    这里用信噪比提升 2 dB 建模
ber_adaptive = ber_ook(P_rx_W * 10^(2/10));

% 5. PPM L=4：每符号 2 bit，对 OOK 功率等效提升 ≈ L·ln(2)
%    平均 BER ≈ (L/2) / (L-1) · erfc(√(E_b/N0 · ln(L)))
%    简化：等效功率提升 L/2 = 2 倍（平均功率相同时峰值更高）
ber_ppm4 = 0.5 * erfc(sqrt(2) * R * eta * 2 * P_rx_W * h * 2 / (2*sqrt(2)*sigma_n));

% 6. 功率 ×10
ber_10x = ber_ook(P_rx_W * 10);

% 7. 功率 ×100
ber_100x = ber_ook(P_rx_W * 100);

% === 组装结果 ===
methods = {'基准 OOK（无优化）', ...
           'LDPC 7% 开销 FEC', ...
           '大孔径 20 mm', ...
           '自适应阈值 OOK', ...
           'PPM L=4', ...
           '发射功率 ×10', ...
           '发射功率 ×100'};
bers = [ber0, ber_ldpc, ber_lenseaperture, ber_adaptive, ber_ppm4, ber_10x, ber_100x];
gains_dB = -10*log10(bers / max(ber0, 1e-20));

result.methods  = methods;
result.bers     = bers;
result.gains_dB = gains_dB;
result.baseline_ber = ber0;
result.ldpc_viable  = ldpc_viable;
result.fec_threshold = fec_threshold;
result.P_rx_W   = P_rx_W;
result.sigma_n  = sigma_n;
result.R        = R;
result.eta      = eta;

% 推荐方案
if ber0 < fec_threshold
    result.recommendation = 'BER 已低于 FEC 门限，直接加 LDPC 可实现近无误通信';
elseif ber_lenseaperture < fec_threshold
    result.recommendation = '扩大接收孔径至 20 mm 后 BER 低于 FEC 门限，推荐大孔径+LDPC';
elseif ber_10x < fec_threshold
    result.recommendation = '提升发射功率 10 倍后 BER 低于 FEC 门限，推荐增功率+LDPC';
else
    result.recommendation = '单一方案不足，建议组合：大孔径 + 大功率 + LDPC';
end
end

function v = getfield_default(s, f, def)
if isfield(s, f), v = s.(f); else, v = def; end
end
