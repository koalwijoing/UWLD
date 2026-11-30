function result = uwld_ber_mitigation(P_rx_W, sigma_n, options)
% 评估各种 BER 降低方案的效果。
% 输入：
%   P_rx_W   接收光功率 (W)。默认是等概率 OOK 的比特平均功率。
%   sigma_n  判决噪声 RMS (A)
%   options  可选字段
%     .responsivity   响应度 A/W (默认 0.30)
%     .coupling       耦合效率 (默认 0.80)
%     .power_reference 'average'（默认）或 'on'（OOK 的“1”电平）
%     .aperture_power_on_W  20 mm 半径轴上圆孔的逐帧积分功率。已包含信道损耗。

if nargin < 3, options = struct(); end
cfg = uwld_receiver_settings(getfield_default(options,'receiver',struct()));
R  = getfield_default(options,'responsivity',cfg.responsivity_a_w);
eta = getfield_default(options,'coupling',cfg.coupling);
assert(getfield_default(options,'h_avg',1)==1, ...
    '传入的接收功率已含信道衰减。请使用发射端链路预算计算水体损耗。');
reference = string(getfield_default(options, 'power_reference', 'average'));
assert(isscalar(reference) && any(reference == ["average","on"]), '未知的 OOK 功率口径。');
validateattributes(P_rx_W, {'numeric'}, {'scalar','real','finite','nonnegative'});
validateattributes(sigma_n, {'numeric'}, {'scalar','real','finite','positive'});
P_on_W = P_rx_W;
if reference == "average", P_on_W = 2*P_rx_W; end

cfg.responsivity_a_w = R;
cfg.coupling = eta;
cfg.decision_noise_rms_a = sigma_n;
receiver = uwld_receiver_settings(cfg);
ber_ook = @(P_on) uwld_ook_midpoint_ber(receiver,P_on);

% 1. 基准
ber0 = ber_ook(P_on_W);

% 2. DVB-S2 LDPC 1/2 软判决：用 uwld_replay_ook_ldpc 实际编码-加噪-译码，
%    10 帧（25 fps）共 6 个 64800 bit 码字。回放统一使用“1”电平功率。
%    BER 为 0 表示 6 个码字（194,400 信息比特）中未观察到错误，并非严格为 0。
fec_threshold = getfield_default(options, 'fec_threshold', 3.8e-3);
slots = floor(receiver.bit_rate/25)-receiver.pilot_bits;
assert(slots>=24,'选定比特率下每帧须容纳导频与至少 24 个载荷比特。');
Fl = max(10,ceil(64800/slots));
assert(Fl<=999,'选定比特率下，999 帧内无法容纳一个 LDPC 码字。');
ldpc = uwld_replay_ook_ldpc(P_on_W*ones(Fl,1), (1:Fl).', ...
    0, true(Fl,1), 25, 1e-3, '1/2', receiver);
ber_ldpc = ldpc.total_ber_ldpc;
ldpc_viable = ldpc.codeword_failures == 0;

% 3. 使用当前光场逐帧积分的功率，保留帧间起伏。
aperture_power_on_W = getfield_default(options, 'aperture_power_on_W', []);
ber_lenseaperture = NaN;
if ~isempty(aperture_power_on_W)
    validateattributes(aperture_power_on_W, {'numeric'}, {'vector','real','finite','nonnegative'});
    ber_lenseaperture = mean(ber_ook(aperture_power_on_W));
end

% 两个倍率是接收端功率的敏感性对照。
ber_10x = ber_ook(P_on_W*10);
ber_100x = ber_ook(P_on_W*100);

% === 组装结果 ===
methods = {'基准 OOK（已知中点）', ...
           'DVB-S2 LDPC 1/2（仿真，信息速率减半）', ...
           '轴上孔径（半径 20 mm）', ...
           '接收“1”电平 ×10', ...
           '接收“1”电平 ×100'};
bers = [ber0,ber_ldpc,ber_lenseaperture,ber_10x,ber_100x];

result.methods  = methods;
result.bers     = bers;
result.receiver = receiver;
result.baseline_ber = ber0;
result.ldpc_viable  = ldpc_viable;
result.fec_threshold = fec_threshold;
result.P_rx_W   = P_rx_W;
result.power_reference = reference;
result.P_rx_on_W = P_on_W;
result.P_rx_average_W = P_on_W/2;
result.aperture_power_on_W = aperture_power_on_W;
result.sigma_n  = sigma_n;
result.R        = R;
result.eta      = eta;
result.ldpc     = struct('rate','1/2','codewords',ldpc.config.codewords, ...
    'info_bits',ldpc.config.info_bits,'errors',ldpc.total_errors_ldpc, ...
    'codeword_failures',ldpc.codeword_failures,'raw_ber',ldpc.total_ber_uncoded);
result.aperture_note = '需要当前接收面完整覆盖半径 20 mm 圆孔。';
if ~isempty(aperture_power_on_W)
    result.aperture_note = sprintf('积分 %d 帧，平均“1”电平 %.3g µW，按未编码 OOK 计算', ...
        numel(aperture_power_on_W),mean(aperture_power_on_W)*1e6);
end

% 推荐方案
result.recommendation = sprintf('LDPC 定功率仿真：%d/%d 个失败码字，%d/%d 个信息比特错误', ...
    ldpc.codeword_failures,ldpc.config.codewords,ldpc.total_errors_ldpc,ldpc.config.info_bits);
end

function v = getfield_default(s, f, def)
if isfield(s, f), v = s.(f); else, v = def; end
end
