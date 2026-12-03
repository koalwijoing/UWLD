function s = uwld_link_settings(parameters)
% 案例的调制方式、纠错编码与 OFDM 基带参数，随案例保存，不进入光学仿真和缓存。
% 旧案例没有这些字段时按 OOK、未编码、64 点 FFT、16 点循环前缀、3σ 直流偏置读取。
% bit_rate 是净信息速率：线路速率 = 净速率 ÷ 码率，采样率 = 线路速率 × 调制方式每比特的采样数。
% 判决噪声与噪声带宽按“净速率下的未编码 OOK”填写，回放时按采样率折算（见 uwld_modem_replay）。
if nargin < 1, parameters = struct(); end
d = uwld_defaults();
for name = ["modulation","fec","ofdm_fft","ofdm_cp","ofdm_bias_sigma","bit_rate"]
    raw.(name) = d.(name);
    if isfield(parameters,name) && ~isempty(parameters.(name)), raw.(name) = parameters.(name); end
end
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
modulation = string(raw.modulation);
assert(isscalar(modulation) && ismember(modulation,modes),'UWLD:LinkSettings', ...
    '调制方式须为 %s 之一。',strjoin(modes,'、'));
fec = string(raw.fec);
assert(isscalar(fec) && ismember(fec,["None","RS","Turbo","LDPC"]),'UWLD:LinkSettings', ...
    '纠错编码须为 None、RS、Turbo 或 LDPC。');
validateattributes(raw.bit_rate,{'numeric'},{'real','scalar','finite','positive'},mfilename,'bit_rate');
ofdm = struct('fft',double(raw.ofdm_fft),'cp',double(raw.ofdm_cp),'bias_sigma',double(raw.ofdm_bias_sigma));
uwld_modem_format("DCO-OFDM",ofdm);               % 不论所选调制，OFDM 参数都须有效，避免存下无效案例
format = uwld_modem_format(modulation,ofdm);
% 每块信息位与编码位，与 uwld_modem_codec 相同（构造编解码器较慢，这里只取码长）。
sizes = struct('None',[1024 1024],'RS',[1784 2040],'Turbo',[1024 3084],'LDPC',[32400 64800]);
kn = sizes.(char(fec));
line_rate = double(raw.bit_rate)*kn(2)/kn(1);
s = struct('modulation',modulation,'fec',fec,'ofdm',ofdm,'net_rate_bps',double(raw.bit_rate), ...
    'code_rate',kn(1)/kn(2),'line_rate_bps',line_rate, ...
    'sample_rate_hz',line_rate*format.samples_per_bit, ...
    'noise_bandwidth_ratio',format.samples_per_bit*kn(2)/kn(1),'label',format.label);
end
