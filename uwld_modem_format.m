function f = uwld_modem_format(mode,ofdm)
% 光强调制的符号格式。相对发射光强以平均值 1 归一化，平均光功率相同的方式之间可直接比较。
% samples_per_bit 为每个线路比特占用的采样（时隙）数，决定采样率与接收带宽。
% ofdm（可选）：DCO-OFDM 的 fft（点数，2 的幂，16–1024）、cp（循环前缀采样数，0–fft）、
% bias_sigma（直流偏置为交流 RMS 的倍数，1–6；对称削波在 0 与 2 倍平均光强处）。默认 64、16、3。
arguments
    mode (1,1) string {mustBeMember(mode,["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM", ...
        "16-PPM","DCO-OFDM","DCO-OFDM-16QAM"])}
    ofdm = []
end
f = struct('mode',mode,'family',"",'order',0,'bits_per_symbol',0,'samples_per_symbol',0, ...
    'samples_per_bit',0,'peak_relative',0,'ofdm_fft',0,'ofdm_cp',0,'ofdm_data_tones',0, ...
    'ofdm_qam_order',0,'ofdm_bias_sigma',0,'label',mode,'baseband',"");
if mode=="OOK" || endsWith(mode,"-PAM")
    M = 2;
    if mode~="OOK", M = double(extractBefore(mode,"-PAM")); end
    f.family = "PAM";
    f.order = M;
    f.bits_per_symbol = log2(M);
    f.samples_per_symbol = 1;
    f.peak_relative = 2;
elseif endsWith(mode,"-PPM")
    M = double(extractBefore(mode,"-PPM"));
    f.family = "PPM";
    f.order = M;
    f.bits_per_symbol = log2(M);
    f.samples_per_symbol = M;
    f.peak_relative = M;
else
    % 直流与奈奎斯特子载波置零，其余正频率子载波的一半（fft/2−1 个）承载数据。
    o = ofdm_parameters(ofdm);
    q = 4;
    if mode=="DCO-OFDM-16QAM", q = 16; end
    f.family = "OFDM";
    f.order = q;
    f.ofdm_fft = o.fft;
    f.ofdm_cp = o.cp;
    f.ofdm_data_tones = f.ofdm_fft/2-1;
    f.ofdm_qam_order = q;
    f.ofdm_bias_sigma = o.bias_sigma;
    f.bits_per_symbol = f.ofdm_data_tones*log2(q);
    f.samples_per_symbol = f.ofdm_fft+f.ofdm_cp;
    f.peak_relative = 2;
    f.label = sprintf("DCO-OFDM（%d-QAM）",q);
    f.baseband = sprintf("%d 点 IFFT · 循环前缀 %d · 直流偏置 %.3gσ",o.fft,o.cp,o.bias_sigma);
end
f.samples_per_bit = f.samples_per_symbol/f.bits_per_symbol;
end

function o = ofdm_parameters(ofdm)
o = struct('fft',64,'cp',16,'bias_sigma',3);
if isempty(ofdm), return; end
assert(isstruct(ofdm) && isscalar(ofdm),'UWLD:OFDMParameters','OFDM 参数须为含 fft、cp、bias_sigma 的结构体。');
for name = ["fft","cp","bias_sigma"]
    if isfield(ofdm,name), o.(name) = double(ofdm.(name)); end
end
assert(isscalar(o.fft) && isfinite(o.fft) && o.fft>=16 && o.fft<=1024 && o.fft==round(o.fft) && ...
    bitand(o.fft,o.fft-1)==0,'UWLD:OFDMParameters','OFDM 子载波点数须为 16–1024 之间 2 的幂。');
assert(isscalar(o.cp) && isfinite(o.cp) && o.cp>=0 && o.cp<=o.fft && o.cp==round(o.cp), ...
    'UWLD:OFDMParameters','OFDM 循环前缀须为 0 到子载波点数之间的整数采样数。');
assert(isscalar(o.bias_sigma) && isfinite(o.bias_sigma) && o.bias_sigma>=1 && o.bias_sigma<=6, ...
    'UWLD:OFDMParameters','OFDM 直流偏置须为交流 RMS 的 1–6 倍。');
end
