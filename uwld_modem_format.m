function f = uwld_modem_format(mode)
% 光强调制的符号格式。相对发射光强以平均值 1 归一化，平均光功率相同的方式之间可直接比较。
% samples_per_bit 为每个线路比特占用的采样（时隙）数，决定采样率与接收带宽。
arguments
    mode (1,1) string {mustBeMember(mode,["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM", ...
        "16-PPM","DCO-OFDM","DCO-OFDM-16QAM"])}
end
f = struct('mode',mode,'family',"",'order',0,'bits_per_symbol',0,'samples_per_symbol',0, ...
    'samples_per_bit',0,'peak_relative',0,'ofdm_fft',0,'ofdm_cp',0,'ofdm_data_tones',0, ...
    'ofdm_qam_order',0,'label',mode);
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
    % 64 点 IFFT、16 点循环前缀；直流与奈奎斯特子载波置零，31 个数据子载波。
    q = 4;
    if mode=="DCO-OFDM-16QAM", q = 16; end
    f.family = "OFDM";
    f.order = q;
    f.ofdm_fft = 64;
    f.ofdm_cp = 16;
    f.ofdm_data_tones = f.ofdm_fft/2-1;
    f.ofdm_qam_order = q;
    f.bits_per_symbol = f.ofdm_data_tones*log2(q);
    f.samples_per_symbol = f.ofdm_fft+f.ofdm_cp;
    f.peak_relative = 2;
    f.label = sprintf("DCO-OFDM（%d-QAM）",q);
end
f.samples_per_bit = f.samples_per_symbol/f.bits_per_symbol;
end
