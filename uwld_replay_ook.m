function o = uwld_replay_ook(power_w,frame0,seed,included,fps,tx_on_w,receiver)
% 未编码 NRZ-OOK。power_w 为帧 × 跟踪方式 × 孔径的“1”电平孔径功率 (W)。
% 归档零起点帧 1 对应历史波形随机流的第一段，0 为启动帧。
% 所有方式、孔径和子谐波模式（相同 seed/frame0）共用发射比特与电流噪声。
% 输出逐帧统计；preview 保存每帧前 24 个载荷比特，时间为帧内微秒。
if nargin<5, fps = 25; end
if nargin<6, tx_on_w = 1e-3; end
if nargin<7 || isempty(receiver)
    receiver = struct();
elseif isnumeric(receiver)
    receiver = struct('decision_noise_rms_a',receiver);
end
receiver = uwld_receiver_settings(receiver);
validateattributes(power_w,{'numeric'},{'real','nonempty'},mfilename,'power_w');
validateattributes(frame0,{'numeric'},{'vector','nonempty','finite','integer','>=',0,'<=',999});
validateattributes(seed,{'numeric'},{'real','scalar','integer','>=',0,'<=',2^32-1-817001});
validateattributes(fps,{'numeric'},{'real','scalar','finite','>=',1});
validateattributes(tx_on_w,{'numeric'},{'real','scalar','positive','finite'});
frame0 = double(frame0(:));
F = numel(frame0);
assert(size(power_w,1)==F && ndims(power_w)<=3 && all(diff(frame0)>0), ...
    '功率首维须与严格递增的归档帧编号一致。');
if nargin<4 || isempty(included)
    included = frame0>0;
end
assert(islogical(included) && isvector(included) && numel(included)==F, ...
    '配对帧标志须为与帧数相同的逻辑向量。');
included = included(:);
assert(any(included) && all(frame0(included)>0),'请至少选择一个有效帧；归档启动帧 0 不参与回放。');
M = size(power_w,2);
A = size(power_w,3);
power = reshape(double(power_w),F,[]);
assert(all(isfinite(power(included,:)) & power(included,:)>=0,'all'), ...
    '共同有效帧的各方式和孔径应有有限非负的接收功率 (W)。');

c = receiver;
c.duration_per_frame_s = 1/double(fps);
c.tx_on_w = double(tx_on_w);
c.tx_off_w = 0;
c.bit_noise_seed = 817001+double(seed);
c.rng_algorithm = 'mt19937ar';
c.bits_per_frame = floor(c.bit_rate/double(fps));
c.payload_bits = c.bits_per_frame-c.pilot_bits;
c.sample_noise_rms_a = c.decision_noise_rms_a*sqrt(c.samples_per_bit);
pilot = repmat(logical([0 1]),1,c.pilot_bits/2);
payloadIdx = c.pilot_bits+1:c.bits_per_frame;
K = 24;
assert(c.payload_bits>=K,'当前帧率下，每帧须容纳 OOK 导频与至少 24 个载荷比特。');
assert(c.bits_per_frame<=2e6,'单帧回放超过 200 万比特，请缩短光场帧间隔。');
legacy_format = fps==25 && c.bit_rate==1e6 && c.samples_per_bit==4 && ...
    c.pilot_bits==128 && strcmp(c.noise_model,'equivalent');
previewIdx = payloadIdx(1:K);
sampleCount = K*c.samples_per_bit;
pv.symbol1 = previewIdx.';
pv.sample_time_us = ((0:sampleCount-1).'+c.pilot_bits*c.samples_per_bit+0.5) ...
    *1e6/(c.bit_rate*c.samples_per_bit);
pv.bit_time_us = (pv.symbol1-0.5)*1e6/c.bit_rate;
pv.tx_bit = nan(K,F);
pv.rx_a = nan(sampleCount,F,M,A);
pv.decision_a = nan(K,F,M,A);
pv.decoded = nan(K,F,M,A);
pv.error = false(K,F,M,A); % 仅在 included 的帧有意义；其他帧均无波形/判决。
errorCount = nan(F,M,A);
threshold = nan(F,M,A);

lastFrame = max(frame0(included));
historical = RandStream('mt19937ar','Seed',c.bit_noise_seed);
framed = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
if ~legacy_format
    c.rng_algorithm = 'mrg32k3a';
elseif lastFrame>99
    c.rng_algorithm = 'mt19937ar_frames_1_to_99_then_mrg32k3a';
end
rowAt = zeros(1,lastFrame+1);
rowAt(frame0(included)+1) = find(included);
for f = 1:lastFrame
    i = rowAt(f+1);
    isHistoricalFrame = legacy_format && f<=99;
    if isHistoricalFrame
        % 旧归档的跳过帧也消耗对应随机数，保证任意帧子集可精确复算。
        bits = rand(historical,1,c.payload_bits)<0.5;
        noise = c.sample_noise_rms_a*randn(historical,c.samples_per_bit,c.bits_per_frame);
        if i==0, continue; end
        previewNoise = noise(:,previewIdx);
    else
        if i==0, continue; end
        framed.Substream = f+1;
        bits = rand(framed,1,c.payload_bits)<0.5;
        % 四个独立高斯样本的积分平均可直接生成。图示时段保留四次采样。
        meanNoise = c.decision_noise_rms_a*randn(framed,1,c.bits_per_frame);
        previewNoise = c.sample_noise_rms_a*randn(framed,c.samples_per_bit,K);
    end
    tx = double([pilot,bits]);
    pv.tx_bit(:,i) = bits(1:K).';
    for g = 1:M*A
        [on,sigma0,sigma1] = uwld_receiver_noise(c,power(i,g));
        previewSamples = previewNoise+on*tx(previewIdx);
        if isHistoricalFrame
            measured = mean(noise+on*tx,1);
        elseif strcmp(c.noise_model,'equivalent')
            measured = meanNoise+on*tx;
            measured(previewIdx) = mean(previewSamples,1);
        else
            sigma = sigma0+(sigma1-sigma0)*tx;
            measured = meanNoise./c.decision_noise_rms_a.*sigma+on*tx;
            previewSamples = previewNoise./c.decision_noise_rms_a.*sigma(previewIdx)+on*tx(previewIdx);
            measured(previewIdx) = mean(previewSamples,1);
        end
        training = measured(1:c.pilot_bits);
        mid = (mean(training(~pilot))+mean(training(pilot)))/2;
        received = measured(payloadIdx)>=mid;
        errorCount(i,g) = nnz(received~=bits);
        threshold(i,g) = mid;
        pv.rx_a(:,i,g) = previewSamples(:);
        pv.decision_a(:,i,g) = measured(previewIdx).';
        pv.decoded(:,i,g) = received(1:K).';
        pv.error(:,i,g) = received(1:K).'~=pv.tx_bit(:,i);
    end
end
totalErrors = reshape(sum(errorCount(included,:,:),1),M,A);
totalBits = nnz(included)*c.payload_bits;
o = struct('errors',errorCount,'ber',errorCount./c.payload_bits,'threshold_a',threshold, ...
    'payload_bits',c.payload_bits,'total_payload_bits',totalBits,'total_errors',totalErrors, ...
    'total_ber',totalErrors./totalBits,'preview',pv,'frame0',frame0,'included',included, ...
    'config',c);
end
