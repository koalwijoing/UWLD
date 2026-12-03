function x = uwld_modem_replay(r,aperture,mode,fec,net_rate_bps,blocks,seed,options)
% 在当前案例的静态居中孔径 CIR 上回放数字调制与纠错编码，统计编码位、信息位和信息块错误。
% 信道：弹道光取解析高斯功率、零时延；散射取普通 MC 圆孔命中的到达时延与功率（同 uwld_cir_replay）。
% 功率：各调制方式的平均发射光功率相同，等于“1”电平功率 input_w 的一半（与等概率 OOK 一致）。
% 噪声：案例的判决噪声对应案例线路速率下的 OOK。接收带宽随采样率成正比，等效噪声 RMS 乘
% sqrt(采样率/案例线路速率)，物理噪声的等效带宽乘同一比值。
% 每个信息块独立编码、成形，块首之前的光路输入为零。
% DCO-OFDM 的子载波点数、循环前缀与直流偏置取自案例参数（uwld_link_settings），可用 options.Ofdm 覆盖。
arguments
    r (1,1) struct
    aperture (1,1) double {mustBeInteger,mustBePositive}
    mode (1,1) string
    fec (1,1) string
    net_rate_bps (1,1) double {mustBePositive,mustBeFinite}
    blocks (1,1) double {mustBeInteger,mustBePositive,mustBeLessThanOrEqual(blocks,1000)} = 4
    seed (1,1) double {mustBeInteger,mustBeNonnegative,mustBeLessThan(seed,4294967296)} = 671281
    options.Progress = []
    options.Ofdm = []
end
ofdm = options.Ofdm;
if isempty(ofdm), ofdm = uwld_link_settings(r.parameters).ofdm; end
format = uwld_modem_format(mode,ofdm);
codec = uwld_modem_codec(fec);
assert(aperture<=numel(r.aperture_radii_m),'无所选孔径。');
receiver = uwld_receiver_settings(r.parameters);
line_rate_bps = net_rate_bps/codec.rate;
fs = line_rate_bps*format.samples_per_bit;
ratio = fs/receiver.bit_rate;
scaled = receiver;
if strcmp(receiver.noise_model,'physical')
    scaled.noise_bandwidth_hz = receiver.noise_bandwidth_hz*ratio;
else
    scaled.decision_noise_rms_a = receiver.decision_noise_rms_a*sqrt(ratio);
end
[taps_on_w,delay_s,power_w] = cir_taps(r,aperture,fs);
average_w = r.parameters.input_w/2;
taps_w = taps_on_w/2;                      % 平均驱动 1 对应平均发射功率 input_w/2
bitStream = RandStream('mrg32k3a','Seed',seed);
noiseStream = RandStream('mrg32k3a','Seed',seed);
noiseStream.Substream = 2;
codedErrors = 0; bitErrors = 0; blockErrors = 0;
tick = tic;
for b = 1:blocks
    info = rand(bitStream,codec.k,1) < 0.5;
    coded = codec.encode(info);
    [llr,wave] = uwld_imdd_waveform(coded,mode,fs,taps_w,scaled,noiseStream,ofdm);
    codedErrors = codedErrors + nnz((llr < 0) ~= coded);
    wrong = nnz(codec.decode(llr) ~= info);
    bitErrors = bitErrors + wrong;
    blockErrors = blockErrors + (wrong > 0);
    if b == 1
        first = wave;
        mean_relative = 0;
        peak_relative = 0;
        clipped = 0;
        samples = 0;
    end
    mean_relative = mean_relative + wave.tx_mean_relative*wave.sample_count;
    peak_relative = max(peak_relative,wave.tx_peak_relative);
    clipped = clipped + wave.clip_fraction*wave.sample_count;
    samples = samples + wave.sample_count;
    if ~isempty(options.Progress) && (toc(tick) > 0.5 || b == blocks)
        options.Progress(b/blocks);
        tick = tic;
    end
end
mean_relative = mean_relative/samples;
mean_delay = sum(delay_s.*power_w)/sum(power_w);
x = struct('modulation',format.label,'mode',mode,'fec',fec,'codec_algorithm',codec.algorithm, ...
    'code_rate',codec.rate,'info_bits_per_block',codec.k,'coded_bits_per_block',codec.n, ...
    'radius_m',r.aperture_radii_m(aperture),'net_rate_bps',net_rate_bps, ...
    'line_rate_bps',line_rate_bps,'sample_rate_hz',fs,'noise_bandwidth_ratio',ratio, ...
    'seed',seed,'block_count',blocks,'block_errors',blockErrors, ...
    'bit_count',blocks*codec.k,'bit_errors',bitErrors,'ber',bitErrors/(blocks*codec.k), ...
    'coded_count',blocks*codec.n,'coded_errors',codedErrors,'coded_ber',codedErrors/(blocks*codec.n), ...
    'tx_mean_w',average_w*mean_relative,'tx_peak_w',average_w*peak_relative, ...
    'rx_mean_w',sum(taps_w)*mean_relative,'clip_fraction',clipped/samples, ...
    'tx_preview_w',average_w*first.tx_preview,'rx_preview_a',first.rx_preview_a, ...
    'tap_power_w',taps_on_w,'mean_delay_s',mean_delay, ...
    'rms_delay_s',sqrt(sum(power_w.*(delay_s-mean_delay).^2)/sum(power_w)), ...
    'receiver',scaled,'soft_model',first.soft_model, ...
    'scope',"静态居中孔径 CIR（弹道光零时延 + 普通 MC 散射时延），已知信道增益的软判决；" + ...
        "不含湍流衰落与对准误差。各方式平均光功率相同，噪声按采样率折算。", ...
    'baseband',format.baseband);
end

function [taps,delay,power] = cir_taps(r,aperture,fs)
% 与 uwld_cir_replay 相同的抽头构造，时隙宽度为一个采样。
delay = 0;
power = r.analytic_ballistic_w(aperture);
s = r.scattering;
if r.parameters.mie && r.parameters.scattering>0 && ~strcmp(r.parameters.mode,'preview')
    assert(isfield(s,'arrivals'), 'UWLD:CIRUnavailable','这个归档没有光子到达光程，请重新运行散射分支。');
    scattered = vertcat(s.arrivals{:,aperture});
    delay = [delay;vertcat(scattered.excess_delay_s)];
    power = [power;vertcat(scattered.power_w)/numel(scattered)];
end
assert(sum(power)>0,'所选居中孔径的光功率为零。');
power = power(:);
delay = delay(:);
d = delay*fs;
k = floor(d);
assert(all(k<=20000),'此采样率下信道尾迹超过 20000 个采样。');
f = d-k;
taps = accumarray([k+1;k+2],[power.*(1-f);power.*f]);
assert(abs(sum(taps)-sum(power))<1e-12*sum(power),'采样重分箱功率账本不闭合。');
end
