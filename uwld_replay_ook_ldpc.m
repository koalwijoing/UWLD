function o = uwld_replay_ook_ldpc(power_w, frame0, seed, included, fps, tx_on_w, ldpc_rate, cal)
% UWLD_REPLAY_OOK_LDPC  DVB-S2 LDPC 编码 NRZ-OOK 回放（软判决）。
% power_w 为 帧 × 跟踪方式 × 孔径 的“1”电平孔径功率 (W)，与 uwld_replay_ook 相同。
% 各有效帧导频之后的载荷槽首尾相接成一条比特流，信息比特按 codec.k 分组编码，
% 码字（64800 bit）可跨帧；流尾不足一个码字的槽位填随机比特，不计入统计。
% 每帧用 128 个 0/1 交替导频估计“0/1”电平与噪声，按高斯模型给出软 LLR。
%
% 本函数是新的 FEC 研究入口，随机流（mrg32k3a，子流 = 帧号+1）与未编码
% uwld_replay_ook 的历史流不同，结果不与验收归档的误码数逐比特对齐。
if nargin < 5 || isempty(fps), fps = 25; end
if nargin < 6 || isempty(tx_on_w), tx_on_w = 1e-3; end
if nargin < 7 || isempty(ldpc_rate), ldpc_rate = '1/2'; end
validateattributes(power_w,{'numeric'},{'real','nonempty'},mfilename,'power_w');
validateattributes(frame0,{'numeric'},{'vector','nonempty','finite','integer','>=',0,'<=',999});
validateattributes(seed,{'numeric'},{'real','scalar','integer','>=',0,'<=',2^32-1-817001});
frame0 = double(frame0(:));
F = numel(frame0);
assert(size(power_w,1)==F && ndims(power_w)<=3 && all(diff(frame0)>0), ...
    '功率首维须与严格递增的归档帧编号一致。');
if nargin < 4 || isempty(included), included = frame0 > 0; end
assert(islogical(included) && numel(included)==F, '配对帧标志须为与帧数相同的逻辑向量。');
included = included(:);
assert(any(included) && all(frame0(included) > 0), '请至少选择一个有效帧；启动帧 0 不参与回放。');
M = size(power_w,2);
A = size(power_w,3);
power = reshape(double(power_w), F, []);
assert(all(isfinite(power(included,:)) & power(included,:) >= 0, 'all'));

codec = uwld_ldpc_codec(ldpc_rate);
c = struct('bit_rate',1e6,'pilot_bits',128,'responsivity_a_w',0.30,'coupling',0.80, ...
    'decision_noise_rms_a',2e-6,'tx_on_w',double(tx_on_w), ...
    'bit_noise_seed',817001+double(seed),'rng_algorithm','mrg32k3a', ...
    'ldpc_standard',codec.standard,'ldpc_rate',ldpc_rate,'ldpc_k',codec.k,'ldpc_n',codec.n, ...
    'llr_model','导频估计电平与噪声的高斯 LLR');
% 可选标定参数（uwld_calibration 的输出或含同名字段的结构）覆盖接收机默认值
if nargin >= 8 && ~isempty(cal)
    for fn = {'responsivity_a_w','coupling','decision_noise_rms_a'}
        if isfield(cal, fn{1}), c.(fn{1}) = double(cal.(fn{1})); end
    end
    if isfield(cal,'source'), c.calibration_source = cal.source; end
end
c.bits_per_frame = floor(c.bit_rate / double(fps));
c.slot_bits = c.bits_per_frame - c.pilot_bits;

rows = find(included);
Fi = numel(rows);
streamBits = Fi * c.slot_bits;
nCodewords = floor(streamBits / codec.n);
assert(nCodewords >= 1, ['所选 %d 帧共 %d 个载荷槽位，不足一个 %d bit 码字；', ...
    '请增加帧数或降低帧率。'], Fi, streamBits, codec.n);
c.codewords = nCodewords;
c.coded_bits = nCodewords * codec.n;
c.info_bits = nCodewords * codec.k;

% 发射比特流：信息比特 → LDPC → 填充尾部
rs = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
info = rand(rs, c.info_bits, 1) < 0.5;
coded = codec.encode(info);
stream = [coded; rand(rs, streamBits - c.coded_bits, 1) < 0.5];
slots = reshape(stream, c.slot_bits, Fi);        % 每列一帧的载荷
pilot = repmat(logical([0 1]), 1, c.pilot_bits/2).';

llr = zeros(streamBits, M*A);
rawErr = zeros(Fi, M*A);
for j = 1:Fi
    f = frame0(rows(j));
    rs.Substream = f + 1;
    noise = c.decision_noise_rms_a * randn(rs, c.bits_per_frame, 1);
    tx = double([pilot; slots(:,j)]);
    for g = 1:M*A
        on = c.responsivity_a_w * c.coupling * power(rows(j), g);
        y = noise + on * tx;
        yp = y(1:c.pilot_bits);
        lo = mean(yp(~pilot)); hi = mean(yp(pilot));
        sig = sqrt((var(yp(~pilot)) + var(yp(pilot))) / 2);
        sig = max(sig, eps);
        yd = y(c.pilot_bits+1:end);
        % log p(y|0)/p(y|1)，正值偏向 0
        llr((j-1)*c.slot_bits+1 : j*c.slot_bits, g) = (hi - lo) / sig^2 * ((lo + hi)/2 - yd);
        rawErr(j,g) = nnz((yd >= (lo + hi)/2) ~= slots(:,j));
    end
end

codedErr = zeros(1, M*A);
infoErr = zeros(1, M*A);
cwFail = zeros(1, M*A);
for g = 1:M*A
    L = llr(1:c.coded_bits, g);
    codedErr(g) = nnz((L < 0) ~= coded);
    dec = codec.decode(L);
    e = dec ~= info;
    infoErr(g) = nnz(e);
    cwFail(g) = nnz(any(reshape(e, codec.k, nCodewords), 1));
end

shape = @(v) reshape(v, M, A);
o = struct( ...
    'raw_errors_per_frame', reshape(rawErr, Fi, M, A), ...
    'total_errors_uncoded', shape(codedErr), ...
    'total_ber_uncoded',    shape(codedErr) / c.coded_bits, ...
    'total_errors_ldpc',    shape(infoErr), ...
    'total_ber_ldpc',       shape(infoErr) / c.info_bits, ...
    'codeword_failures',    shape(cwFail), ...
    'info_rate_bps',        c.info_bits / (Fi / double(fps)), ...
    'frame0', frame0, 'included', included, 'config', c, ...
    'codec', struct('standard',codec.standard,'rate',ldpc_rate, ...
        'k',codec.k,'n',codec.n,'overhead',codec.overhead));
end
