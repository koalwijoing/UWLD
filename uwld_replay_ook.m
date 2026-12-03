function o = uwld_replay_ook(power_w,frame0,seed,included,fps,tx_on_w,receiver,progress,useParallel)
% 未编码 NRZ-OOK。power_w 为帧 × 跟踪方式 × 孔径的“1”电平孔径功率 (W)。
% 归档零起点帧 1 对应历史波形随机流的第一段，0 为启动帧。
% 所有方式、孔径和子谐波模式（相同 seed/frame0）共用发射比特与电流噪声。
% 输出逐帧统计；preview 保存每帧前 24 个载荷比特，时间为帧内微秒。
% useParallel 启用独立子流帧的线程并行。历史连续随机流仍按原顺序计算。
if nargin<5, fps = 25; end
if nargin<6, tx_on_w = 1e-3; end
if nargin<7 || isempty(receiver)
    receiver = struct();
elseif isnumeric(receiver)
    receiver = struct('decision_noise_rms_a',receiver);
end
if nargin<8 || isempty(progress), progress = @(~) []; end
if nargin<9, useParallel = false; end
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
K = 24;
assert(c.payload_bits>=K,'当前帧率下，每帧须容纳 OOK 导频与至少 24 个载荷比特。');
% 单帧不超过 200 万比特时按原代码整帧计算；更长的帧（如 25 帧/s 下的 100 Mb/s）
% 分段计算，内存不随单帧比特数增长，结果与整帧计算逐位相同。
chunked = c.bits_per_frame>2e6;
if ~chunked
    payloadIdx = c.pilot_bits+1:c.bits_per_frame;
end
legacy_format = fps==25 && c.bit_rate==1e6 && c.samples_per_bit==4 && ...
    c.pilot_bits==128 && strcmp(c.noise_model,'equivalent');
previewIdx = c.pilot_bits+(1:K);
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
if ~legacy_format
    c.rng_algorithm = 'mrg32k3a';
elseif lastFrame>99
    c.rng_algorithm = 'mt19937ar_frames_1_to_99_then_mrg32k3a';
end
if useParallel && ~legacy_format
    [parts,results] = parallel_frames(power_w,frame0,seed,included,fps,tx_on_w, ...
        receiver,c.bits_per_frame,M*A,progress);
    if ~isempty(results)
        for p = 1:numel(results)
            rows = parts{p};
            r = results{p};
            errorCount(rows,:,:) = r.errors;
            threshold(rows,:,:) = r.threshold_a;
            pv.tx_bit(:,rows) = r.preview.tx_bit;
            pv.rx_a(:,rows,:,:) = r.preview.rx_a;
            pv.decision_a(:,rows,:,:) = r.preview.decision_a;
            pv.decoded(:,rows,:,:) = r.preview.decoded;
            pv.error(:,rows,:,:) = r.preview.error;
        end
        progress(1);
        o = pack_result(errorCount,threshold,pv,frame0,included,c);
        return
    end
end

historical = RandStream('mt19937ar','Seed',c.bit_noise_seed);
framed = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
if chunked
    % 第二个句柄跳过同一子流里载荷比特所用的均匀数，再抽噪声，抽取次序与整帧代码相同。
    skipped = RandStream('mrg32k3a','Seed',c.bit_noise_seed);
end
rowAt = zeros(1,lastFrame+1);
rowAt(frame0(included)+1) = find(included);
for f = 1:lastFrame
    progress((f-1)/lastFrame);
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
        if chunked
            r = chunked_frame(c,framed,skipped,f,power(i,:),pilot,K, ...
                @(part) progress((f-1+part)/lastFrame));
            pv.tx_bit(:,i) = r.tx_bit;
            for g = 1:M*A
                errorCount(i,g) = r.errors(g);
                threshold(i,g) = r.mid(g);
                pv.rx_a(:,i,g) = r.rx_a(:,g);
                pv.decision_a(:,i,g) = r.decision_a(:,g);
                pv.decoded(:,i,g) = r.decoded(:,g);
                pv.error(:,i,g) = r.decoded(:,g)~=pv.tx_bit(:,i);
            end
            continue
        end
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
progress(1);
o = pack_result(errorCount,threshold,pv,frame0,included,c);
end

function o = pack_result(errorCount,threshold,pv,frame0,included,c)
[~,M,A] = size(errorCount);
totalErrors = reshape(sum(errorCount(included,:,:),1),M,A);
totalBits = nnz(included)*c.payload_bits;
o = struct('errors',errorCount,'ber',errorCount./c.payload_bits,'threshold_a',threshold, ...
    'payload_bits',c.payload_bits,'total_payload_bits',totalBits,'total_errors',totalErrors, ...
    'total_ber',totalErrors./totalBits,'preview',pv,'frame0',frame0,'included',included, ...
    'config',c);
end

function [parts,results] = parallel_frames(power,frame0,seed,included,fps,tx,receiver,bits,streams,progress)
rows = find(included);
parts = {};
results = {};
% 估算按帧的随机数与各接收流的判决工作量，短回放可以直接复用现有池。
serialSeconds = numel(rows)*bits*(streams+2)/8e7;
progress(0);
pool = uwld_parallel_pool(numel(rows),serialSeconds);
if isempty(pool), return; end
workers = min([pool.NumWorkers,numel(rows),6]);
if workers<2, return; end
edges = round(linspace(0,numel(rows),workers+1));
parts = cell(1,workers);
for p = 1:workers
    parts{p} = rows(edges(p)+1:edges(p+1));
end

jobs = parallel.FevalFuture.empty(1,0);
try
    for p = 1:workers
        i = parts{p};
        jobs(p) = parfeval(pool,@uwld_replay_ook,1, ...
            power(i,:,:),frame0(i),seed,true(size(i)),fps,tx,receiver);
    end
catch
    if ~isempty(jobs), cancel(jobs); end
    return
end
cleanup = onCleanup(@() cancel(jobs));
outputs = cell(size(parts));
finished = 0;
while finished<numel(rows)
    % 限时等待让主线程继续处理进度和停止请求。工作线程不访问 GUI。
    try
        [p,result] = fetchNext(jobs,0.1);
    catch
        progress(0);
        return
    end
    if ~isempty(p)
        outputs{p} = result;
        finished = finished+numel(parts{p});
    end
    if finished<numel(rows), progress(finished/numel(rows)); end
end
results = outputs;
end

function r = chunked_frame(c,framed,skipped,f,power,pilot,K,progress)
% 单帧超过 200 万比特时分段回放一帧（只用于 mrg32k3a 子流帧）。
% 整帧代码在子流 f+1 中依次抽：载荷比特 rand、整帧均值噪声 randn、预览四采样 randn。
% 这里 framed 分段抽载荷比特；skipped 先分段跳过同样多的均匀数，再分段抽均值噪声，
% 最后抽预览噪声。分段抽取与整段抽取得到同一串随机数，逐元素运算和导频阈值也相同，
% 所以误码数、阈值和预览量与整帧计算逐位相同。每段至多 2^20 比特。
chunk = 2^20;
P = c.pilot_bits;
G = numel(power);
skipped.Substream = f+1;
for a = 1:chunk:c.payload_bits
    rand(skipped,1,min(chunk,c.payload_bits-a+1));
end
on = zeros(1,G);
sigma0 = on;
sigma1 = on;
for g = 1:G
    [on(g),sigma0(g),sigma1(g)] = uwld_receiver_noise(c,power(g));
end
equivalent = strcmp(c.noise_model,'equivalent');
mid = zeros(1,G);
errors = zeros(1,G);
a = 1;
while a<=c.bits_per_frame
    progress((a-1)/c.bits_per_frame);
    if a==1
        b = min(max(chunk,P+K),c.bits_per_frame);   % 首段含全部导频与预览比特
    else
        b = min(a+chunk-1,c.bits_per_frame);
    end
    bits = rand(framed,1,b-max(a,P+1)+1)<0.5;
    if a==1
        tx = double([pilot,bits]);
        head = bits(1:K);
    else
        tx = double(bits);
    end
    meanNoise = c.decision_noise_rms_a*randn(skipped,1,b-a+1);
    for g = 1:G
        if equivalent
            measured = meanNoise+on(g)*tx;
        else
            sigma = sigma0(g)+(sigma1(g)-sigma0(g))*tx;
            measured = meanNoise./c.decision_noise_rms_a.*sigma+on(g)*tx;
        end
        if a==1
            training = measured(1:P);
            mid(g) = (mean(training(~pilot))+mean(training(pilot)))/2;
            % 预览比特的判决值要等全部均值噪声抽完后用四采样平均替换，这里先跳过。
            errors(g) = nnz((measured(P+K+1:end)>=mid(g))~=bits(K+1:end));
        else
            errors(g) = errors(g)+nnz((measured>=mid(g))~=bits);
        end
    end
    a = b+1;
end
previewNoise = c.sample_noise_rms_a*randn(skipped,c.samples_per_bit,K);
txPreview = double(head);
r = struct('tx_bit',head.','mid',mid,'rx_a',zeros(c.samples_per_bit*K,G), ...
    'decision_a',zeros(K,G),'decoded',false(K,G));
for g = 1:G
    if equivalent
        previewSamples = previewNoise+on(g)*txPreview;
    else
        sigma = sigma0(g)+(sigma1(g)-sigma0(g))*txPreview;
        previewSamples = previewNoise./c.decision_noise_rms_a.*sigma+on(g)*txPreview;
    end
    decision = mean(previewSamples,1);
    received = decision>=mid(g);
    errors(g) = errors(g)+nnz(received~=head);
    r.rx_a(:,g) = previewSamples(:);
    r.decision_a(:,g) = decision.';
    r.decoded(:,g) = received.';
end
r.errors = errors;
end
