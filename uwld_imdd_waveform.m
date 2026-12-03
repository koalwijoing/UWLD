function [llr,info] = uwld_imdd_waveform(bits,mode,fs,taps_w,receiver,stream,ofdm)
% IM/DD real nonnegative optical samples. Each input bit receives one soft
% output, log P(y|bit=0)/P(y|bit=1). The FIR input before sample 1 is dark.
% Relative drive has mean 1; taps_w is the received power per tap at mean drive.
% Formats come from uwld_modem_format: OOK and M-PAM (Gray), M-PPM, DCO-OFDM with 4/16-QAM.
% ofdm (optional): DCO-OFDM fft points, cyclic prefix and DC bias (see uwld_modem_format); default 64/16/3.
arguments
    bits (:,1) {mustBeNonempty}
    mode (1,1) string
    fs (1,1) double {mustBeFinite,mustBePositive}
    taps_w (:,1) double {mustBeFinite,mustBeNonnegative,mustBeNonempty}
    receiver (1,1) struct
    stream (1,1) RandStream
    ofdm = []
end
assert((isnumeric(bits) || islogical(bits)) && isreal(bits) && all(bits==0 | bits==1), ...
    'UWLD:Bits','发射比特必须为 0 或 1。');
bits = logical(bits);
format = uwld_modem_format(mode,ofdm);
c = uwld_receiver_settings(receiver);
last = find(taps_w>0,1,'last');
if isempty(last), last = 1; end
taps_w = taps_w(1:last);
total_w = sum(taps_w);
info = struct('sample_rate_hz',fs,'clip_fraction',0,'clip_lower_fraction',0, ...
    'clip_upper_fraction',0,'nominal_mean_relative',1, ...
    'ofdm_fft',0,'ofdm_cp',0,'ofdm_data_tones',0,'ofdm_bias_sigma',0);
M = format.order;

switch format.family
    case "PAM"
        levels = 2*(0:M-1).'/(M-1);
        labels = gray_labels(M); % Gray labels in intensity order.
        [index,padding] = symbol_indices(bits,labels);
        tx = levels(index);
    case "PPM"
        labels = logical(dec2bin(0:M-1)-'0'); % first bit is the MSB.
        [index,padding] = symbol_indices(bits,labels);
        slots = zeros(M,numel(index));
        slots(index.' + (0:numel(index)-1)*M) = M;
        tx = slots(:);
    case "OFDM"
        N = format.ofdm_fft;
        cp = format.ofdm_cp;
        D = format.ofdm_data_tones;
        assert(last-1<=cp,'UWLD:OFDMShortCP', ...
            'CIR 记忆为 %d 个采样，超过 %d 点循环前缀。请降低采样率或使用更长前缀的模型。',last-1,cp);
        padding = mod(-numel(bits),format.bits_per_symbol);
        padded = [bits;false(padding,1)];
        if M==4
            pairs = reshape(padded,2,[]);
            symbols = ((1-2*double(pairs(1,:)))+1i*(1-2*double(pairs(2,:))))/sqrt(2);
        else
            % Square 16-QAM, Gray per dimension: bits 1-2 select I, bits 3-4 select Q.
            quads = reshape(padded,4,[]);
            qam_axis = [-3;-1;1;3]/sqrt(10);
            labels4 = gray_labels(4);
            symbols = (qam_axis(symbol_indices(reshape(quads(1:2,:),[],1),labels4)) ...
                + 1i*qam_axis(symbol_indices(reshape(quads(3:4,:),[],1),labels4))).';
        end
        positive = reshape(symbols,D,[]);
        spectrum = [zeros(1,size(positive,2));positive; ...
                    zeros(1,size(positive,2));conj(flipud(positive))];
        % sqrt(2D)/N is the RMS of the zero-mean, unit-energy IFFT.
        % Fixed symmetric clipping keeps ensemble mean optical drive equal to 1.
        scale = N/(format.ofdm_bias_sigma*sqrt(2*D));
        ac = scale*real(ifft(spectrum,[],1));
        raw = 1 + [ac(end-cp+1:end,:);ac];
        info.clip_lower_fraction = nnz(raw<0)/numel(raw);
        info.clip_upper_fraction = nnz(raw>2)/numel(raw);
        info.clip_fraction = info.clip_lower_fraction+info.clip_upper_fraction;
        tx = max(0,min(2,raw(:)));
        info.ofdm_fft = N; info.ofdm_cp = cp;
        info.ofdm_data_tones = D; info.ofdm_bias_sigma = format.ofdm_bias_sigma;
end

% The optical link acts on watts before the configured current/noise model.
received_w = filter(taps_w,1,tx);
[mean_a,~,sigma_a] = uwld_receiver_noise(c,received_w);
y = mean_a + sigma_a.*randn(stream,size(mean_a));

switch format.family
    case "PAM"
        logp = level_likelihood(y,levels,total_w,c);
        llr = bit_likelihood(logp,labels);
        soft_model = "已知静态增益与各电平高斯方差，逐符号软判决；时隙间串扰保留在接收波形中";
    case "PPM"
        logp = level_likelihood(y,[0;M],total_w,c);
        % The all-off term for a whole symbol cancels across candidate slots.
        scores = reshape(logp(:,2)-logp(:,1),M,[]).';
        llr = bit_likelihood(scores,labels);
        soft_model = "根据脉冲与空时隙的高斯似然比较全部脉位；时隙间串扰保留在接收波形中";
    case "OFDM"
        block = reshape(y,N+cp,[]);
        bins = fft(block(cp+1:end,:),[],1);
        [reference_a,~,sigma_ref] = uwld_receiver_noise(c,total_w);
        % Matched form of the one-tap frequency-domain equalizer avoids a
        % division by channel nulls. Re/Im labels use the same sign.
        response = fft(taps_w,N,1);
        if total_w>0, response = response*(reference_a/total_w)*scale; end
        matched = conj(response(2:D+1)).*bins(2:D+1,:);
        if M==4
            L = 2*sqrt(2)*matched / max(N*sigma_ref^2,realmin);
            llr = reshape([real(L(:)).';imag(L(:)).'],[],1);
        else
            % Per dimension: Re(z) = |h|^2 a + noise of variance |h|^2 N sigma^2 / 2.
            gain = repmat(abs(response(2:D+1)).^2,1,size(matched,2));
            spread = max(gain(:)*N*sigma_ref^2,realmin);
            I = bit_likelihood(-(real(matched(:))-gain(:).*qam_axis.').^2./spread,labels4);
            Q = bit_likelihood(-(imag(matched(:))-gain(:).*qam_axis.').^2./spread,labels4);
            llr = reshape([reshape(I,2,[]);reshape(Q,2,[])],[],1);
        end
        soft_model = "已知静态 CIR 的逐子载波相干均衡；软判决使用平均光功率处的噪声方差，削波畸变未单独白化";
end
llr = llr(1:numel(bits));
info.soft_model = soft_model;
info.sample_count = numel(tx);
info.padding_bits = padding;
info.tx_mean_relative = mean(tx);
info.tx_peak_relative = max(tx);
preview = 1:min(256,numel(tx));
info.tx_preview = tx(preview);
info.rx_preview_a = y(preview);
end

function labels = gray_labels(M)
% Binary Gray labels of M levels in level order, first bit is the MSB.
value = (0:M-1).';
labels = logical(dec2bin(bitxor(value,bitshift(value,-1)),log2(M))-'0');
end

function [index,pad] = symbol_indices(bits,labels)
width = size(labels,2);
pad = mod(-numel(bits),width);
groups = reshape([bits;false(pad,1)],width,[]).';
weights = 2.^(width-1:-1:0).';
% Convert binary labels to the (possibly Gray-ordered) level index.
lookup = zeros(size(labels,1),1);
lookup(1+double(labels)*weights) = 1:size(labels,1);
index = lookup(1+double(groups)*weights);
end

function logp = level_likelihood(y,levels,total_w,c)
[center,~,sigma] = uwld_receiver_noise(c,total_w*levels.');
sigma = max(sigma,sqrt(realmin));
logp = -0.5*((y-center)./sigma).^2-log(sigma);
end

function llr = bit_likelihood(scores,labels)
out = zeros(size(scores,1),size(labels,2));
for b = 1:size(labels,2)
    out(:,b) = logsum(scores(:,~labels(:,b)))-logsum(scores(:,labels(:,b)));
end
llr = reshape(out.',[],1);
end

function a = logsum(x)
m = max(x,[],2);
a = m+log(sum(exp(x-m),2));
end