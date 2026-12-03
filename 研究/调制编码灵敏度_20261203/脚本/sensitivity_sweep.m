function sensitivity_sweep(root,outdir,noise,only)
% 各调制方式与纠错编码在 100 Mb/s 净速率下达到 BER 3e-3 所需的平均接收光功率。
% 信道：静态平坦（单抽头，无衰落、无散射时延），只看调制、编码和接收机噪声。
% 接收机：与 研究/阶段指标预演_20261203 的 100 m 配置相同（PIN，响应度 0.30 A/W，耦合 0.80；
%   物理噪声：100 Mb/s 时等效带宽 50 MHz、热噪声 100 pA/√Hz、另计信号散粒噪声；
%   等效噪声：100 Mb/s 时 20 µA RMS）。噪声按采样率折算，同 uwld_modem_replay。
% 两种门限：
%   译码后：信息位 BER = 3e-3（未编码时即线路 BER）；
%   译码前：编码后线路比特的 BER = 3e-3，用同一调制在该编码线路速率下的未编码回放求得
%           （线路比特统计上与随机比特相同，噪声带宽按同一线路速率折算）。
% 求法：同一种子（共用随机数）下先按 2 dB 步长粗找跨越 3e-3 的区间，再用完整统计量二分到
%   区间 ≤ 0.1 dB，按 log10(BER) 对功率 (dB) 线性内插。功率为平均接收光功率，“1”电平为其两倍。
% only：可选，只跑名字含该字符串的组合（试算用）。
arguments
    root (1,:) char
    outdir (1,:) char
    noise (1,1) string {mustBeMember(noise,["physical","equivalent"])}
    only (1,1) string = ""
end
addpath(root,'-begin');
if ~isfolder(outdir), mkdir(outdir); end
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
fecs = ["None","RS","Turbo","LDPC"];
net = 100e6;
target = 3e-3;
seed = 675301;
receiver = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',20e-6, ...
    'noise_model',char(noise),'noise_bandwidth_hz',50e6,'thermal_density_a_sqrt_hz',1e-10, ...
    'background_power_w',0,'dark_current_a',0,'apd_gain',1,'apd_excess_factor',1, ...
    'bit_rate',100e6,'samples_per_bit',4,'pilot_bits',128);
% 完整统计量（第二阶段每个功率点的信息块数）；粗找时用约十分之一
full = struct('None',1000,'RS',600,'Turbo',400,'LDPC',60);
jobs = {};
for mode = modes
    for fec = fecs
        codec = uwld_modem_codec(fec);
        jobs(end+1,:) = {mode,fec,"post",net,fec}; %#ok<AGROW>
        if fec~="None"
            jobs(end+1,:) = {mode,fec,"pre",net/codec.rate,"None"}; %#ok<AGROW>
        end
    end
end
rows = {};
csvFile = fullfile(outdir,sprintf('sensitivity_%s.csv',noise));
for j = 1:size(jobs,1)
    [mode,fec,kind,rate,runFec] = jobs{j,:};
    name = sprintf('%s %s %s',mode,fec,kind);
    if strlength(only)>0 && ~contains(name,only), continue; end
    t = tic;
    blocks = full.(char(runFec));
    eval_at = @(dbm,n) point(mode,runFec,rate,dbm,n,receiver,seed);
    p0 = anchor_dbm(mode,rate,receiver,target);
    [p3,trace] = find_threshold(eval_at,p0,blocks,target);
    last = trace(end);
    rows(end+1,:) = {mode,fec,kind,net,rate,p3,10^(p3/10)*1e-3,trace.n_points, ...
        last.lo_dbm,last.hi_dbm,last.lo_ber,last.hi_ber,last.lo_errors,last.hi_errors,last.bits, ...
        toc(t)}; %#ok<AGROW>
    fprintf('SENS %s %-15s %-5s %-4s rate %.4g Mb/s: %.3f dBm (%.4g uW) bracket [%.3f %.3f] BER [%.3g %.3g] bits %d, %d points, %.1f s\n', ...
        noise,mode,fec,kind,rate/1e6,p3,10^(p3/10)*1e3,last.lo_dbm,last.hi_dbm,last.lo_ber,last.hi_ber, ...
        last.bits,trace.n_points,toc(t));
    T = cell2table(rows,'VariableNames',{'modulation','fec','threshold','net_bps','run_line_bps', ...
        'required_avg_dbm','required_avg_w','points','lo_dbm','hi_dbm','lo_ber','hi_ber', ...
        'lo_errors','hi_errors','bits_per_point','seconds'});
    writetable(T,csvFile);
end
fprintf('SENS_DONE %s %d curves\n',noise,size(rows,1));
end

function r = point(mode,fec,rate,dbm,blocks,receiver,seed)
% 平均接收光功率 dbm（dBm）下的一次回放。“1”电平功率为平均值的两倍（平均驱动为 1）。
avg_w = 10^(dbm/10)*1e-3;
o = uwld_replay_modem(2*avg_w,0,0,seed,true,1,1,receiver,mode,fec,rate,blocks);
r = struct('ber',o.ber,'coded_ber',o.coded_ber,'errors',o.total_bit_errors, ...
    'bits',o.bit_count,'blocks',blocks);
end

function dbm = anchor_dbm(mode,rate,receiver,target)
% 起点：同一噪声下 OOK 中点判决达到 target 的平均功率（只作粗找的起点）。
f = uwld_modem_format(mode);
c = uwld_receiver_settings(receiver);
ratio = rate*f.samples_per_bit/c.bit_rate;
if strcmp(c.noise_model,'physical')
    c.noise_bandwidth_hz = c.noise_bandwidth_hz*ratio;
else
    c.decision_noise_rms_a = c.decision_noise_rms_a*sqrt(ratio);
end
[~,s0] = uwld_receiver_noise(c,0);
q = sqrt(2)*erfcinv(2*target);
on_w = 2*q*s0/(c.responsivity_a_w*c.coupling);
dbm = 10*log10(on_w/2/1e-3);
end

function [p3,trace] = find_threshold(eval_at,p0,blocks,target)
% 第一阶段：约十分之一统计量，2 dB 步长找跨越区间；第二阶段：完整统计量二分到 ≤ 0.1 dB。
coarse = max(2,ceil(blocks/10));
lo = p0; r = eval_at(lo,coarse); n = 1;
if r.ber > target
    hi = lo;
    while true
        hi = hi+2; r = eval_at(hi,coarse); n = n+1;
        if r.ber <= target, break; end
        lo = hi;
        assert(n < 40,'粗找 40 次仍未到 3e-3。');
    end
else
    hi = lo;
    while true
        lo = lo-2; r = eval_at(lo,coarse); n = n+1;
        if r.ber > target, break; end
        hi = lo;
        assert(n < 40,'粗找 40 次仍未越过 3e-3。');
    end
end
% 第二阶段：两端用完整统计量确认，不跨越时向外扩 1 dB
L = eval_at(lo,blocks); H = eval_at(hi,blocks); n = n+2;
while L.ber <= target, lo = lo-1; L = eval_at(lo,blocks); n = n+1; end
while H.ber > target, hi = hi+1; H = eval_at(hi,blocks); n = n+1; end
while hi-lo > 0.1
    mid = (lo+hi)/2;
    M = eval_at(mid,blocks); n = n+1;
    if M.ber > target
        lo = mid; L = M;
    else
        hi = mid; H = M;
    end
end
floorBer = 0.5/H.bits;                       % 零误码时按半个错误计，只用于内插
a = log10(max(L.ber,floorBer)); b = log10(max(H.ber,floorBer));
if a==b
    p3 = (lo+hi)/2;
else
    p3 = lo+(log10(target)-a)/(b-a)*(hi-lo);
end
trace = struct('n_points',n,'lo_dbm',lo,'hi_dbm',hi,'lo_ber',L.ber,'hi_ber',H.ber, ...
    'lo_errors',L.errors,'hi_errors',H.errors,'bits',H.bits);
end
