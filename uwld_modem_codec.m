function codec = uwld_modem_codec(fec)
% 单个完整码块。软信息统一采用 log(P(bit=0)/P(bit=1))，0 表示无证据。
% RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。
arguments
    fec (1,1) string {mustBeMember(fec,["None","RS","Turbo","LDPC"])}
end
k = 1024;
tail_bits = 0;
iterations = 0;
interleaver_seed = [];
switch fec
    case "None"
        n = k;
        algorithm = "未编码，逐比特硬判决";
        encoder = @(bits) bits;
        decoder = @(llr) llr < 0;
    case "RS"
        % CCSDS 常用的 RS(255,223)，GF(2^8) 默认本原多项式，每符号 8 bit，可纠 16 个符号错。
        k = 223*8;
        n = 255*8;
        rsEnc = comm.RSEncoder(255,223,'BitInput',true);
        rsDec = comm.RSDecoder(255,223,'BitInput',true);
        algorithm = "RS(255,223)，硬判决代数译码，每码字可纠 16 个 8 bit 符号";
        encoder = @(bits) rsEnc(double(bits));
        % 超出纠错能力时译码器原样返回系统位的硬判决。
        decoder = @(llr) rsDec(double(llr < 0));
    case "Turbo"
        trellis = poly2trellis(4,[13 15],13);
        interleaver_seed = 681231;
        stream = RandStream('mt19937ar','Seed',interleaver_seed);
        indices = randperm(stream,k).';
        tail_bits = 2 * log2(trellis.numStates) * log2(trellis.numOutputSymbols);
        n = 3*k + tail_bits;
        iterations = 6;
        enc = comm.TurboEncoder(trellis,indices);
        dec = comm.TurboDecoder(trellis,indices,iterations,'Algorithm','True APP');
        algorithm = "并行级联双八状态 RSC，双终止，True APP";
        encoder = @(bits) enc(bits);
        % comm.TurboDecoder 的输入约定为正值支持 1。
        decoder = @(llr) dec(-llr);
    case "LDPC"
        legacy = uwld_ldpc_codec('1/2');
        k = legacy.k;
        n = legacy.n;
        iterations = legacy.max_iterations;
        algorithm = "DVB-S2 normal frame，" + string(legacy.dec_cfg.Algorithm);
        encoder = legacy.encode;
        % 始终把浮点数传作软 LLR，包括仅含 0 和 1 的观测。
        decoder = @(llr) ldpcDecode(llr,legacy.dec_cfg,iterations, ...
            'DecisionType','hard','OutputFormat','info');
end
codec = struct('name',fec,'k',k,'n',n,'rate',k/n,'iterations',iterations, ...
    'tail_bits',tail_bits,'interleaver_seed',interleaver_seed,'algorithm',algorithm, ...
    'llr_convention',"log(P(0)/P(1))",'encode',@encode_block,'decode',@decode_block);

    function out = encode_block(bits)
        validateattributes(bits,{'numeric','logical'}, ...
            {'vector','numel',k,'real','binary'},mfilename,'bits');
        out = logical(encoder(logical(bits(:))));
    end

    function out = decode_block(llr)
        validateattributes(llr,{'numeric'}, ...
            {'vector','numel',n,'real','finite'},mfilename,'llr');
        llr = double(llr(:));
        if all(llr==0)
            % 整块擦除时所有信息字似然相同，统一选全零信息字破平局。
            out = false(k,1);
        else
            out = logical(decoder(llr));
        end
    end
end
