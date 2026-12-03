function o = uwld_replay_modem(ballistic_w,scatter_w,frame0,seed,included,fps,tx_on_w,receiver, ...
    mode,fec,net_rate_bps,blocks_per_frame,options)
% 在逐帧衰落信道上回放数字调制与纠错编码，统计每帧的编码位、信息位和信息块错误。
% ballistic_w、scatter_w：帧 × 跟踪方式 × 孔径的“1”电平孔径功率 (W)，分别为弹道光和散射光，
% 两者之和即接收回放的孔径功率。included 为帧 × 1（各方式共用）或帧 × 方式 × 孔径的有效帧标志。
% 信道：一帧内不变（准静态）。弹道光零时延；散射光按 options.ScatterDelay 的到达时延分布
% （delay_s、power_w，静态居中孔径普通 MC，见 uwld_replay_channel）分摊，总量取该帧的散射功率；
% 不给分布时散射光也按零时延。抽头按采样宽度线性分到相邻采样，与 uwld_modem_replay 相同。
% 功率、噪声与软判决同 uwld_modem_replay：平均发射光功率为 tx_on_w 的一半，噪声按采样率折算，
% 接收端已知本帧的信道增益与抽头（理想信道估计，不计导频开销）。
% 每个有效帧独立发送 blocks_per_frame 个信息块，块首之前的光路输入为零；块数不超过一帧时长内
% 线路速率能传的码块数。随机流 mrg32k3a，种子为 seed：帧 f（从 0 起）的信息位取子流 2f+1、
% 噪声取子流 2f+2，各跟踪方式与孔径共用，所以某一帧的结果与其他帧是否参与无关。
% options.Ofdm：DCO-OFDM 的子载波点数、循环前缀与直流偏置（见 uwld_modem_format）；为空时取
% receiver 中的 ofdm_fft、ofdm_cp、ofdm_bias_sigma（案例参数），没有这些字段时为 64、16、3σ。
arguments
    ballistic_w double {mustBeReal}
    scatter_w double {mustBeReal}
    frame0 (:,1) double {mustBeInteger,mustBeNonnegative}
    seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThan(seed,4294967296)}
    included logical
    fps (1,1) double {mustBePositive,mustBeFinite}
    tx_on_w (1,1) double {mustBePositive,mustBeFinite}
    receiver (1,1) struct
    mode (1,1) string
    fec (1,1) string
    net_rate_bps (1,1) double {mustBePositive,mustBeFinite}
    blocks_per_frame (1,1) double {mustBeInteger,mustBePositive,mustBeLessThanOrEqual(blocks_per_frame,1000)} = 1
    options.ScatterDelay = []
    options.Progress = []
    options.Ofdm = []
end
F = numel(frame0);
assert(size(ballistic_w,1)==F && ndims(ballistic_w)<=3 && isequal(size(scatter_w),size(ballistic_w)), ...
    'UWLD:ModemReplayInput','弹道光与散射光功率须同尺寸，首维与帧编号一致。');
assert(all(diff(frame0)>0),'UWLD:ModemReplayInput','帧编号须严格递增。');
M = size(ballistic_w,2);
A = size(ballistic_w,3);
G = M*A;
if size(included,1)==F && numel(included)==F
    included = repmat(included(:),1,G);
end
assert(numel(included)==F*G && size(included,1)==F, 'UWLD:ModemReplayInput', ...
    '有效帧标志须为帧 × 1 或帧 × 方式 × 孔径。');
included = reshape(included,F,G);
assert(any(included,'all'),'UWLD:ModemReplayInput','请至少选择一个有效帧。');
ballistic = reshape(ballistic_w,F,G);
scatter = reshape(scatter_w,F,G);
assert(all(isfinite(ballistic(included)) & ballistic(included)>=0 & ...
    isfinite(scatter(included)) & scatter(included)>=0), 'UWLD:ModemReplayInput', ...
    '有效帧的弹道光与散射光功率须为有限非负值 (W)。');

ofdm = options.Ofdm;
if isempty(ofdm), ofdm = uwld_link_settings(receiver).ofdm; end
format = uwld_modem_format(mode,ofdm);
codec = uwld_modem_codec(fec);
base = uwld_receiver_settings(receiver);
line_rate_bps = net_rate_bps/codec.rate;
fs = line_rate_bps*format.samples_per_bit;
ratio = fs/base.bit_rate;
scaled = base;
if strcmp(base.noise_model,'physical')
    scaled.noise_bandwidth_hz = base.noise_bandwidth_hz*ratio;
else
    scaled.decision_noise_rms_a = base.decision_noise_rms_a*sqrt(ratio);
end
frame_bits = line_rate_bps/fps;
capacity = floor(frame_bits/codec.n*(1+1e-12));
assert(capacity>=1,'UWLD:ModemBlockTooLong', ...
    '一个码块 %d 位，长于一帧时长内的 %.0f 个线路比特。请提高净速率或换用较短的编码。', ...
    codec.n,frame_bits);
assert(blocks_per_frame<=capacity,'UWLD:ModemBlocks', ...
    '一帧时长内最多传 %d 个码块，当前填了 %d 个。',capacity,blocks_per_frame);
N = blocks_per_frame;
delay = read_profile(options.ScatterDelay,fs);

frames = find(any(included,2));
units = nnz(included)*N;
done = 0;
tick = tic;
codedErr = NaN(F,G);
bitErr = NaN(F,G);
blockErr = NaN(F,G);
bitStream = RandStream('mrg32k3a','Seed',seed);
noiseStream = RandStream('mrg32k3a','Seed',seed);
samples = 0; txSum = 0; peak = 0; clipped = 0; soft_model = "";
for i = frames(:).'
    f0 = frame0(i);
    bitStream.Substream = 2*f0+1;
    info = false(codec.k,N);
    coded = false(codec.n,N);
    for b = 1:N
        info(:,b) = rand(bitStream,codec.k,1) < 0.5;
        coded(:,b) = codec.encode(info(:,b));
    end
    first = true;
    for g = find(included(i,:))
        taps_w = frame_taps(ballistic(i,g),scatter(i,g),delay,fs)/2;   % 平均驱动 1 对应 tx_on_w/2
        noiseStream.Substream = 2*f0+2;
        ce = 0; be = 0; ke = 0;
        for b = 1:N
            [llr,wave] = uwld_imdd_waveform(coded(:,b),mode,fs,taps_w,scaled,noiseStream,ofdm);
            ce = ce + nnz((llr < 0) ~= coded(:,b));
            wrong = nnz(codec.decode(llr) ~= info(:,b));
            be = be + wrong;
            ke = ke + (wrong > 0);
            if first
                % 发射波形只取决于比特，同一帧各方式相同，只统计一次。
                samples = samples + wave.sample_count;
                txSum = txSum + wave.tx_mean_relative*wave.sample_count;
                peak = max(peak,wave.tx_peak_relative);
                clipped = clipped + wave.clip_fraction*wave.sample_count;
                soft_model = wave.soft_model;
            end
            done = done + 1;
            if ~isempty(options.Progress) && (toc(tick) > 0.5 || done == units)
                options.Progress(done/units);
                tick = tic;
            end
        end
        first = false;
        codedErr(i,g) = ce;
        bitErr(i,g) = be;
        blockErr(i,g) = ke;
    end
end

frameCount = sum(included,1);
total = @(x) reshape(sum(x.*included,1,'omitnan'),M,A);
blockCount = reshape(frameCount*N,M,A);
cube = @(x) reshape(x,F,M,A);
mean_relative = txSum/samples;
scope = "逐帧准静态信道：每帧的弹道光与散射光孔径功率来自所选对准方法，弹道光零时延，";
if isempty(delay.delay_s)
    scope = scope + "散射光也按零时延（无到达时延记录）；";
else
    scope = scope + "散射光按静态居中孔径 MC 的到达时延分布；";
end
scope = scope + sprintf("接收端已知每帧信道，不计导频开销；每帧独立发送 %d 个信息块。",N) + ...
    "各方式平均光功率相同，噪声按采样率折算。";
o = struct('modulation',format.label,'mode',mode,'fec',fec,'codec_algorithm',codec.algorithm, ...
    'code_rate',codec.rate,'info_bits_per_block',codec.k,'coded_bits_per_block',codec.n, ...
    'net_rate_bps',net_rate_bps,'line_rate_bps',line_rate_bps,'sample_rate_hz',fs, ...
    'noise_bandwidth_ratio',ratio,'blocks_per_frame',N,'block_capacity_per_frame',capacity, ...
    'seed',seed,'frame0',frame0,'included',reshape(included,F,M,A), ...
    'frame_count',reshape(frameCount,M,A), ...
    'coded_errors',cube(codedErr),'bit_errors',cube(bitErr),'block_errors',cube(blockErr), ...
    'total_coded_errors',total(codedErr),'total_bit_errors',total(bitErr), ...
    'total_block_errors',total(blockErr),'block_count',blockCount, ...
    'bit_count',blockCount*codec.k,'coded_count',blockCount*codec.n, ...
    'coded_ber',total(codedErr)./(blockCount*codec.n),'ber',total(bitErr)./(blockCount*codec.k), ...
    'bler',total(blockErr)./blockCount, ...
    'tx_mean_w',tx_on_w/2*mean_relative,'tx_peak_w',tx_on_w/2*peak,'clip_fraction',clipped/samples, ...
    'scatter_delay',delay.summary,'receiver',scaled,'soft_model',soft_model,'scope',scope, ...
    'baseband',format.baseband);
end

function d = read_profile(profile,fs)
% 散射光到达时延分布。power_w 只用于相对权重，绝对量由每帧的散射功率给出。
% 没有到达（小孔径时 MC 可能没有命中）或总功率为零时，散射光按零时延。
d = struct('delay_s',zeros(0,1),'power_w',zeros(0,1),'total_w',0, ...
    'summary',struct('arrivals',0,'mean_delay_s',0,'rms_delay_s',0,'max_delay_s',0));
if isempty(profile), return; end
assert(isstruct(profile) && isscalar(profile) && all(isfield(profile,{'delay_s','power_w'})), ...
    'UWLD:ModemReplayInput','散射时延分布须含 delay_s 与 power_w。');
delay = double(profile.delay_s(:));
power = double(profile.power_w(:));
assert(numel(delay)==numel(power) && all(isfinite(delay) & delay>=0) && ...
    all(isfinite(power) & power>=0), 'UWLD:ModemReplayInput', ...
    '散射时延分布须为等长的有限非负向量。');
total = sum(power);
if ~(total>0), return; end
assert(all(floor(delay*fs)<=20000),'UWLD:ModemReplayInput','此采样率下信道尾迹超过 20000 个采样。');
average = sum(delay.*power)/total;
d.delay_s = delay;
d.power_w = power;
d.total_w = total;
d.summary = struct('arrivals',numel(delay),'mean_delay_s',average, ...
    'rms_delay_s',sqrt(sum(power.*(delay-average).^2)/total),'max_delay_s',max(delay));
end

function taps = frame_taps(ballistic,scattered,d,fs)
% 与 uwld_modem_replay 的 cir_taps 相同：弹道光在零时延，散射光按到达时延，线性分到相邻采样。
% 本帧散射功率等于分布总功率时，抽头与静态 CIR 逐位相同。
if isempty(d.delay_s)
    taps = ballistic+scattered;
    return
end
power = [ballistic;d.power_w*(scattered/d.total_w)];
delay = [0;d.delay_s];
x = delay*fs;
k = floor(x);
f = x-k;
taps = accumarray([k+1;k+2],[power.*(1-f);power.*f]);
end
