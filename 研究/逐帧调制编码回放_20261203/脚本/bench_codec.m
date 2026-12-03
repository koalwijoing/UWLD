% Time one block of each codec and one waveform pass of each modulation (flat channel).
addpath('E:/UWLD');
fecs = ["None","RS","Turbo","LDPC"];
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
receiver = uwld_receiver_settings(struct());
for fec = fecs
    codec = uwld_modem_codec(fec);
    s = RandStream('mrg32k3a','Seed',1);
    info = rand(s,codec.k,1) < 0.5;
    tic; coded = codec.encode(info); te = toc;
    llr = 4*(1-2*double(coded)) + 2*randn(s,codec.n,1);
    codec.decode(llr);   % warm-up
    tic; for j = 1:3, out = codec.decode(llr); end; td = toc/3;
    fprintf('CODEC %s k=%d n=%d encode %.4f s decode %.4f s errors %d\n',fec,codec.k,codec.n,te,td,nnz(out~=info));
end
taps = 1.2e-7;   % W at mean drive, flat channel
for mode = modes
    f = uwld_modem_format(mode);
    s = RandStream('mrg32k3a','Seed',2);
    bits = rand(s,64800,1) < 0.5;
    fs = 2e6*f.samples_per_bit;
    uwld_imdd_waveform(bits,mode,fs,taps,receiver,s);
    tic; for j = 1:3, [llr,w] = uwld_imdd_waveform(bits,mode,fs,taps,receiver,s); end; tw = toc/3;
    fprintf('WAVE %s 64800 bits %.4f s samples %d hard errors %d\n',mode,tw,w.sample_count,nnz((llr<0)~=bits));
end
fprintf('BENCH_DONE\n');
