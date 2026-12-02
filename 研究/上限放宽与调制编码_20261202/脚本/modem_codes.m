function modem_codes()
% 编码器与回放入口核对：
% 1 各码无噪声往返与 RS 纠错能力；2 平坦信道上回放入口的噪声折算与解析误码率；
% 3 同一净速率下的编码增益；4 种子可复现；5 各组合耗时。
addpath('E:\UWLD');
ok = true;
% ---- 1 noiseless round trip and RS strength
for fec = ["None","RS","Turbo","LDPC"]
    c = uwld_modem_codec(fec);
    s = RandStream('mrg32k3a','Seed',3);
    info = rand(s,c.k,1)<0.5;
    coded = c.encode(info);
    back = c.decode(8*(1-2*double(coded)));
    same = isequal(back,info) && numel(coded)==c.n;
    ok = ok && same;
    fprintf('CODEC %-5s k %5d n %5d rate %.4f: noiseless round trip %d | %s\n',fec,c.k,c.n,c.rate,same,c.algorithm);
end
c = uwld_modem_codec("RS");
s = RandStream('mrg32k3a','Seed',4);
info = rand(s,c.k,1)<0.5;
coded = c.encode(info);
for t = [16 17]
    hard = coded;
    symbols = randperm(s,255,t);
    for q = symbols, hard((q-1)*8+(1:8)) = ~hard((q-1)*8+(1:8)); end
    back = c.decode(4*(1-2*double(hard)));
    fprintf('CODEC RS with %d corrupted 8-bit symbols: decoded equal %d (expected %d), info bit errors %d\n', ...
        t,isequal(back,info),t<=16,nnz(back~=info));
    ok = ok && (isequal(back,info)==(t<=16));
end
% ---- 2 flat channel through uwld_modem_replay: noise scaling against theory.
% Each modulation is driven to its own target BER; the theory uses the scaled per-sample noise.
p = uwld_defaults(); p.mie = false; p.scattering = 0; p.input_w = 1e-3;
sigma = p.decision_noise_rms_a; R = p.bit_rate; Rr = p.responsivity_a_w*p.coupling;
for target = [1e-2 1e-3]
    for mode = ["OOK","2-PPM","4-PPM","4-PAM"]
        f = uwld_modem_format(mode);
        ss = sigma*sqrt(f.samples_per_bit);             % per-sample noise after scaling
        Iavg = fzero(@(v) log(max(scaled_theory(mode,v,ss),realmin))-log(target),[1e-3 100]*sigma);
        r = flat_run(p,2*Iavg/Rr);                    % analytic "1"-level power
        x = uwld_modem_replay(r,1,mode,"None",R,min(1000,ceil(1e3/target/1024)),11);
        th = scaled_theory(mode,Iavg,ss);
        ratio = x.coded_ber/th;
        pass = abs(ratio-1)<0.12;
        ok = ok && pass;
        fprintf(['SCALE %-6s target %.0e: sample rate %.4g MS/s (x%.3g of case rate), noise RMS %.4g uA, ' ...
            'Iavg/sigma_case %.4g, %d bits, BER %.4g vs theory %.4g, ratio %.3f, pass %d\n'],mode,target, ...
            x.sample_rate_hz/1e6,x.noise_bandwidth_ratio,x.receiver.decision_noise_rms_a*1e6,Iavg/sigma, ...
            x.coded_count,x.coded_ber,th,ratio,pass);
    end
end
% ---- 3 coding gain at the same net rate
for target = [2e-2 1e-3]
    Iavg = sigma*sqrt(2)*erfcinv(2*target);
    r = flat_run(p,2*Iavg/Rr);
    for fec = ["None","RS","Turbo","LDPC"]
        blocks = 64; if fec=="LDPC", blocks = 8; end
        tic; x = uwld_modem_replay(r,1,"OOK",fec,R,blocks,12); t = toc;
        fprintf(['GAIN OOK uncoded-target %.0e %-5s: line %.4g Mb/s, channel BER %.4g, info BER %.4g ' ...
            '(%d/%d), failed blocks %d/%d, %.1f s\n'],target,fec,x.line_rate_bps/1e6,x.coded_ber, ...
            x.ber,x.bit_errors,x.bit_count,x.block_errors,x.block_count,t);
    end
end
% ---- 4 reproducibility
r = flat_run(p,2*sigma*2/Rr);
a = uwld_modem_replay(r,1,"16-PPM","Turbo",R,3,21);
b = uwld_modem_replay(r,1,"16-PPM","Turbo",R,3,21);
c2 = uwld_modem_replay(r,1,"16-PPM","Turbo",R,3,22);
fprintf('REPRO same seed identical %d, different seed differs %d\n',isequaln(a,b),~isequaln(a.coded_errors,c2.coded_errors) || ~isequaln(a.tx_preview_w,c2.tx_preview_w));
ok = ok && isequaln(a,b);
% ---- 5 every combination runs; timing per block
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
r = flat_run(p,2*sigma*3/Rr);
for mode = modes
    line = sprintf('COMBO %-15s',mode);
    for fec = ["None","RS","Turbo","LDPC"]
        tic; x = uwld_modem_replay(r,1,mode,fec,R,2,31); t = toc;
        line = [line sprintf(' | %s info BER %.3g coded %.3g %.2f s/block',fec,x.ber,x.coded_ber,t/2)]; %#ok<AGROW>
    end
    fprintf('%s\n',line);
end
fprintf('CODES all checks pass %d\n',ok);
end

function r = flat_run(p,on_w)
% Minimal result struct: one centered aperture, ballistic power only, zero delay.
r = struct('parameters',p,'aperture_radii_m',3e-3,'analytic_ballistic_w',on_w, ...
    'scattering',struct());
end

function th = scaled_theory(mode,Iavg,ss)
Q = @(z) 0.5*erfc(z/sqrt(2));
switch mode
    case "OOK", th = Q(Iavg/ss);
    case "2-PPM", th = Q(2*Iavg/(sqrt(2)*ss));
    case "4-PPM"
        A = 4*Iavg/ss;
        pc = integral(@(u) exp(-u.^2/2)/sqrt(2*pi).*(0.5*erfc(-(u+A)/sqrt(2))).^3,-Inf,Inf, ...
            'AbsTol',1e-14,'RelTol',1e-10);
        th = (1-pc)*2/3;
    case "4-PAM"
        d = Iavg*2/3;
        th = 0.75*Q(d/2/ss) + 0.5*Q(3*d/2/ss) - 0.25*Q(5*d/2/ss);
end
end
