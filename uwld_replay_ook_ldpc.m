function o = uwld_replay_ook_ldpc(power_w, frame0, seed, included, fps, tx_on_w, ldpc_rate, cal, progress)
% UWLD_REPLAY_OOK_LDPC  DVB-S2 LDPC 编码 NRZ-OOK 回放（软判决）。
% power_w 为 帧 × 跟踪方式 × 孔径 的“1”电平孔径功率 (W)，与 uwld_replay_ook 相同。
% 各有效帧导频之后的载荷槽首尾相接成一条比特流，信息比特按 codec.k 分组编码，
% 码字（64800 bit）可跨帧；流尾不足一个码字的槽位填随机比特，不计入统计。
% 每帧用配置的 0/1 交替导频估计电平。物理模式按两电平各自的噪声方差给出软 LLR。
%
% 本函数是新的 FEC 研究入口，随机流（mrg32k3a，子流 = 帧号+1）与未编码
% uwld_replay_ook 的历史流不同，结果不与验收归档的误码数逐比特对齐。
if nargin < 5 || isempty(fps), fps = 25; end
if nargin < 6 || isempty(tx_on_w), tx_on_w = 1e-3; end
if nargin < 7 || isempty(ldpc_rate), ldpc_rate = '1/2'; end
interactive = nargin>=9 && ~isempty(progress);
if ~interactive, progress = @(~) []; end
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
if nargin < 8 || isempty(cal), cal = struct(); end
receiver = uwld_receiver_settings(cal);
c = struct('bit_rate',receiver.bit_rate,'pilot_bits',receiver.pilot_bits,'responsivity_a_w',receiver.responsivity_a_w, ...
    'coupling',receiver.coupling,'decision_noise_rms_a',receiver.decision_noise_rms_a,'tx_on_w',double(tx_on_w), ...
    'bit_noise_seed',817001+double(seed),'rng_algorithm','mrg32k3a', ...
    'ldpc_standard',codec.standard,'ldpc_rate',ldpc_rate,'ldpc_k',codec.k,'ldpc_n',codec.n, ...
    'llr_model','导频估计电平与噪声的高斯 LLR');
if isfield(cal,'source'), c.calibration_source = cal.source; end
c.bits_per_frame = floor(c.bit_rate / double(fps));
c.slot_bits = c.bits_per_frame - c.pilot_bits;
assert(c.slot_bits>=24,'当前帧率下，每帧须容纳导频与至少 24 个载荷槽。');
if strcmp(receiver.noise_model,'physical')
    c.llr_model = '信号相关方差的高斯 LLR，电平由导频估计';
end
c.receiver = receiver;

rows = find(included);
Fi = numel(rows);
streamBits = Fi * c.slot_bits;
nCodewords = floor(streamBits / codec.n);
assert(nCodewords >= 1, ['所选 %d 帧共 %d 个载荷槽位，不足一个 %d bit 码字；', ...
    '请增加帧数或降低帧率。'], Fi, streamBits, codec.n);
c.codewords = nCodewords;
c.coded_bits = nCodewords * codec.n;
c.info_bits = nCodewords * codec.k;

if streamBits*M*A > 3e7 || (interactive && nCodewords>16)
    % 超过原整段内存预算（如 100 Mb/s）时按码字流式编码、分段计算 LLR、逐码字译码，
    % 随机数次序与下面的整段代码相同，结果逐位相同。
    [rawErr,codedErr,infoErr,cwFail] = stream_ldpc(c,codec,receiver,power,rows,frame0,progress);
else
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
        progress(0.75*(j-1)/Fi);
        f = frame0(rows(j));
        rs.Substream = f + 1;
        noise = c.decision_noise_rms_a * randn(rs, c.bits_per_frame, 1);
        tx = double([pilot; slots(:,j)]);
        for g = 1:M*A
            [on,sigma0,sigma1] = uwld_receiver_noise(receiver,power(rows(j),g));
            physical = strcmp(receiver.noise_model,'physical');
            if physical
                y = noise/c.decision_noise_rms_a.*(sigma0+(sigma1-sigma0)*tx) + on*tx;
            else
                y = noise + on*tx;
            end
            yp = y(1:c.pilot_bits);
            lo = mean(yp(~pilot)); hi = mean(yp(pilot));
            sig = sqrt((var(yp(~pilot)) + var(yp(pilot))) / 2);
            sig = max(sig, eps);
            yd = y(c.pilot_bits+1:end);
            % log p(y|0)/p(y|1)，正值偏向 0
            if physical
                L = log(sigma1/sigma0) + ((yd-hi)/sigma1).^2/2 - ((yd-lo)/sigma0).^2/2;
            else
                L = (hi-lo)/sig^2*((lo+hi)/2-yd);
            end
            llr((j-1)*c.slot_bits+1 : j*c.slot_bits, g) = L;
            if physical
                rawErr(j,g) = nnz((L<0)~=slots(:,j));
            else
                rawErr(j,g) = nnz((yd >= (lo + hi)/2) ~= slots(:,j));
            end
        end
    end

    codedErr = zeros(1, M*A);
    infoErr = zeros(1, M*A);
    cwFail = zeros(1, M*A);
    for g = 1:M*A
        progress(0.75+0.25*(g-1)/(M*A));
        L = llr(1:c.coded_bits, g);
        codedErr(g) = nnz((L < 0) ~= coded);
        dec = codec.decode(L);
        e = dec ~= info;
        infoErr(g) = nnz(e);
        cwFail(g) = nnz(any(reshape(e, codec.k, nCodewords), 1));
    end
end

progress(1);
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

function [rawErr,codedErr,infoErr,cwFail] = stream_ldpc(c,codec,receiver,power,rows,frame0,progress)
% 流式 LDPC 回放。整段代码的随机数次序：主流（子流 1）先抽全部信息比特，再抽尾部填充；
% 帧 f 的噪声取自子流 f+1。这里按码字顺序从主流抽信息比特并逐个编码，信息比特用完后
% 再抽填充；每帧分段（每段至多 2^20 比特）抽噪声、算 LLR；码字的 LLR 收齐即译码。
% 分段抽取与整段抽取得到同一串随机数，逐码字编码、译码与整段编码、译码结果相同，
% 内存不随帧数和单帧比特数增长。
G = size(power,2);
Fi = numel(rows);
n = codec.n;
k = codec.k;
P = c.pilot_bits;
chunk = 2^20;
pilot = repmat(logical([0 1]), 1, P/2).';
physical = strcmp(receiver.noise_model,'physical');
bitStream = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
noiseStream = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
queue = false(0,1);        % 已生成、尚未送入帧的发射比特
infoQ = false(k,0);        % 已生成、尚未译码的码字
codedQ = false(n,0);
llrQ = zeros(0,G);         % 这些码字已算出的 LLR
made = 0;
padded = false;
used = 0;                  % 已送入帧的发射比特数
decoded = 0;
rawErr = zeros(Fi,G);
codedErr = zeros(1,G);
infoErr = zeros(1,G);
cwFail = zeros(1,G);
on = zeros(1,G); sigma0 = on; sigma1 = on; lo = on; hi = on; sig = on;
for j = 1:Fi
    noiseStream.Substream = frame0(rows(j)) + 1;
    for g = 1:G
        [on(g),sigma0(g),sigma1(g)] = uwld_receiver_noise(receiver,power(rows(j),g));
    end
    a = 1;
    while a <= c.bits_per_frame
        progress(((j-1)+(a-1)/c.bits_per_frame)/Fi);
        if a == 1
            b = min(max(chunk,P),c.bits_per_frame);      % 首段含全部导频
        else
            b = min(a+chunk-1,c.bits_per_frame);
        end
        m = b - max(a,P+1) + 1;                          % 本段载荷槽数
        while numel(queue) < m
            if made < c.codewords
                info = rand(bitStream, k, 1) < 0.5;
                coded = codec.encode(info);
                queue = [queue; coded]; %#ok<AGROW>
                infoQ(:,end+1) = info; %#ok<AGROW>
                codedQ(:,end+1) = coded; %#ok<AGROW>
                made = made + 1;
            else
                assert(~padded,'LDPC 流式回放的发射比特流长度不一致。');
                queue = [queue; rand(bitStream, Fi*c.slot_bits - c.coded_bits, 1) < 0.5]; %#ok<AGROW>
                padded = true;
            end
        end
        slots = queue(1:m);
        queue(1:m) = [];
        noise = c.decision_noise_rms_a * randn(noiseStream, b-a+1, 1);
        if a == 1
            tx = double([pilot; slots]);
        else
            tx = double(slots);
        end
        keep = min(m, max(0, c.coded_bits-used));       % 落在码字区的槽数
        part = zeros(keep,G);
        for g = 1:G
            if physical
                y = noise/c.decision_noise_rms_a.*(sigma0(g)+(sigma1(g)-sigma0(g))*tx) + on(g)*tx;
            else
                y = noise + on(g)*tx;
            end
            if a == 1
                yp = y(1:P);
                lo(g) = mean(yp(~pilot)); hi(g) = mean(yp(pilot));
                sig(g) = sqrt((var(yp(~pilot)) + var(yp(pilot))) / 2);
                sig(g) = max(sig(g), eps);
                yd = y(P+1:end);
            else
                yd = y;
            end
            % log p(y|0)/p(y|1)，正值偏向 0
            if physical
                L = log(sigma1(g)/sigma0(g)) + ((yd-hi(g))/sigma1(g)).^2/2 - ((yd-lo(g))/sigma0(g)).^2/2;
                rawErr(j,g) = rawErr(j,g) + nnz((L<0)~=slots);
            else
                L = (hi(g)-lo(g))/sig(g)^2*((lo(g)+hi(g))/2-yd);
                rawErr(j,g) = rawErr(j,g) + nnz((yd >= (lo(g) + hi(g))/2) ~= slots);
            end
            part(:,g) = L(1:keep);
        end
        llrQ = [llrQ; part]; %#ok<AGROW>
        used = used + m;
        full = floor(size(llrQ,1)/n);
        if full>0
            span = 1:full*n;
            sent = codedQ(:,1:full);
            reference = infoQ(:,1:full);
            for g = 1:G
                Lc = reshape(llrQ(span,g),n,full);
                codedErr(g) = codedErr(g) + nnz((Lc < 0) ~= sent);
                % 保留现有编解码接口按码字识别的 0/1 硬信息约定。
                hard = all(Lc==0 | Lc==1,1);
                Lc(:,hard) = 4*(1-2*Lc(:,hard));
                e = reshape(codec.decode(Lc),k,full) ~= reference;
                infoErr(g) = infoErr(g) + nnz(e);
                cwFail(g) = cwFail(g) + nnz(any(e,1));
            end
        end
        llrQ(1:full*n,:) = [];
        infoQ(:,1:full) = [];
        codedQ(:,1:full) = [];
        decoded = decoded + full;
        a = b + 1;
    end
end
assert(decoded == c.codewords && isempty(llrQ) && isempty(queue) && used == Fi*c.slot_bits, ...
    'LDPC 流式回放的码字账本不闭合。');
end
