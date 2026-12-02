function modem_noclip()
% 平坦信道、等效高斯噪声下，未编码各调制方式的误比特率与解析值对照。
% 解析值按符号最大似然硬判决计算（PAM 中点门限、PPM 取最大时隙、OFDM 逐维中点门限）；
% 平台按逐比特软信息的符号判决，两者在这些信噪比下几乎相同。OFDM 解析值不计削波。
addpath('E:\UWLD'); addpath(fullfile(fileparts(mfilename('fullpath')),'noclip'),'-begin');
assert(contains(which('uwld_imdd_waveform'),'noclip'));
rec = struct('noise_model','equivalent','responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',1e-6);
Ravg = 0.24;                                   % A/W at mean drive
modes = ["DCO-OFDM","DCO-OFDM-16QAM"];
allOk = true;
for mode = modes
    f = uwld_modem_format(mode);
    for target = [1e-2 1e-3]
        sigma = rec.decision_noise_rms_a;
        I = solve_current(f,target,sigma);    % mean signal current giving the target BER
        P = I/Ravg;
        nbits = f.bits_per_symbol*ceil(max(4e5,5000/target)/f.bits_per_symbol);
        stream = RandStream('mrg32k3a','Seed',7);
        bits = rand(stream,nbits,1)<0.5;
        tic;
        [llr,info] = uwld_imdd_waveform(bits,mode,1e6,P,rec,stream);
        t = toc;
        ber = nnz((llr<0)~=bits)/nbits;
        theory = ber_theory(f,I,sigma);
        ratio = ber/theory;
        tol = 0.10; if f.family=="OFDM", tol = 0.15; end
        ok = abs(ratio-1)<=tol;
        allOk = allOk && ok;
        fprintf(['NOCLIP %-15s target %.0e: I/sigma %.4g, %d bits, simulated BER %.4g, theory %.4g, ' ...
            'ratio %.3f, tx mean %.4f peak %.3f clip %.2e, %.2f s, pass %d\n'], mode,target,I/sigma, ...
            nbits,ber,theory,ratio,info.tx_mean_relative,info.tx_peak_relative,info.clip_fraction,t,ok);
    end
end
fprintf('NOCLIP all within tolerance %d\n',allOk);
end

function I = solve_current(f,target,sigma)
I = fzero(@(v) log(max(ber_theory(f,v,sigma),realmin))-log(target),[1e-3 100]*sigma);
end

function p = ber_theory(f,I,sigma)
M = f.order;
switch f.family
    case "PAM"
        levels = I*2*(0:M-1)/(M-1);
        p = pam_ber(levels,sigma,gray(M));
    case "PPM"
        A = M*I/sigma;
        pc = integral(@(u) phi(u).*Phi(u+A).^(M-1),-Inf,Inf,'AbsTol',1e-14,'RelTol',1e-10);
        p = (1-pc)*(M/2)/(M-1);
    case "OFDM"
        N = f.ofdm_fft; D = f.ofdm_data_tones;
        scale = N/(3*sqrt(2*D));
        sd = sigma*sqrt(N/2);                  % noise per real dimension of an FFT bin
        if M==4
            p = 0.5*erfc(I*scale/sqrt(2)/sd/sqrt(2));
        else
            p = pam_ber(I*scale*[-3 -1 1 3]/sqrt(10),sd,gray(4));
        end
end
end

function p = pam_ber(levels,sigma,labels)
M = numel(levels);
t = [-Inf,(levels(1:end-1)+levels(2:end))/2,Inf];
errors = 0;
for i = 1:M
    for j = 1:M
        if i==j, continue; end
        pj = Phi((t(j+1)-levels(i))/sigma)-Phi((t(j)-levels(i))/sigma);
        errors = errors+pj*nnz(labels(i,:)~=labels(j,:));
    end
end
p = errors/(M*size(labels,2));
end

function labels = gray(M)
v = (0:M-1).';
labels = dec2bin(bitxor(v,bitshift(v,-1)),log2(M))-'0';
end

function y = phi(u)
y = exp(-u.^2/2)/sqrt(2*pi);
end

function y = Phi(u)
y = 0.5*erfc(-u/sqrt(2));
end
