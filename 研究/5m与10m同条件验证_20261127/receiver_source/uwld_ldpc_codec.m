function codec = uwld_ldpc_codec(rate)
% UWLD_LDPC_CODEC  DVB-S2 标准 LDPC 编解码器（Communications Toolbox）。
% rate: '1/2' | '2/3' | '3/4' | '5/6' | '9/10'，默认 '1/2'。
% 码长 n = 64800，信息位 k = rate*64800（DVB-S2 normal frame）。
% encode(bits)  : 逻辑列向量，长度补零到 k 的整数倍后逐码字编码。
% decode(llr)   : LLR 列向量（正值偏向比特 0），长度须为 n 的整数倍；
%                 也接受 0/1 硬比特（换算为 ±4 的 LLR，仅用于自检）。
% 返回 decode 输出为 k 的整数倍的逻辑列向量。
if nargin < 1, rate = '1/2'; end
r = str2num(rate); %#ok<ST2NM> 只接受上面列出的分数字符串
valid = {'1/2','2/3','3/4','5/6','9/10'};
assert(any(strcmp(rate, valid)), '未知码率：%s，支持 %s。', rate, strjoin(valid, ' / '));

H = dvbs2ldpc(r);
enc_cfg = ldpcEncoderConfig(H);
dec_cfg = ldpcDecoderConfig(H);
n = enc_cfg.BlockLength;
k = enc_cfg.NumInformationBits;

codec = struct('rate_str', rate, 'standard', 'DVB-S2 normal frame', ...
    'k', k, 'n', n, 'overhead', (n - k) / n, 'max_iterations', 50, ...
    'enc_cfg', enc_cfg, 'dec_cfg', dec_cfg);
codec.encode = @(bits) encode_ldpc(bits, enc_cfg, k, n);
codec.decode = @(llr)  decode_ldpc(llr,  dec_cfg, k, n, codec.max_iterations);
end

function coded = encode_ldpc(bits, enc_cfg, k, n)
bits = logical(bits(:));
pad = mod(-numel(bits), k);
bits = [bits; false(pad, 1)];
nblk = numel(bits) / k;
coded = ldpcEncode(reshape(bits, k, nblk), enc_cfg);   % n × nblk
coded = logical(coded(:));
assert(numel(coded) == nblk * n);
end

function info = decode_ldpc(llr, dec_cfg, k, n, maxIter)
llr = double(llr(:));
if all(llr == 0 | llr == 1)
    llr = 4 * (1 - 2 * llr);
end
assert(mod(numel(llr), n) == 0, 'LLR 长度须为码长 %d 的整数倍。', n);
nblk = numel(llr) / n;
info = ldpcDecode(reshape(llr, n, nblk), dec_cfg, maxIter, ...
    'DecisionType', 'hard', 'OutputFormat', 'info');
info = logical(info(:));
assert(numel(info) == nblk * k);
end
