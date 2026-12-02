function probe_rng()
% 100 Mbps fix probes: RandStream chunking, LDPC per-codeword decode, current replay cost.
addpath('E:\UWLD');
seed = 817001+638000;
% 1) rand/randn chunk concatenation on mrg32k3a substreams
ok = true;
cases = {1000,[1 7 64]; 1000003,[2^20 333331]; 4194304,[2^20 1000000 333331]};
for sub = [2 37 101]
    for q = 1:size(cases,1)
        N = cases{q,1};
        s = RandStream('mrg32k3a','Seed',seed); s.Substream = sub;
        u = rand(s,1,N); z = randn(s,1,N+17); w = randn(s,4,24);
        t = RandStream('mrg32k3a','Seed',seed);
        for chunk = cases{q,2}
            t.Substream = sub;
            uu = zeros(1,N); a = 1;
            while a<=N, b = min(a+chunk-1,N); uu(a:b) = rand(t,1,b-a+1); a = b+1; end
            zz = zeros(1,N+17); a = 1;
            while a<=N+17, b = min(a+chunk-1,N+17); zz(a:b) = randn(t,1,b-a+1); a = b+1; end
            ww = randn(t,4,24);
            same = isequal(u,uu) && isequal(z,zz) && isequal(w,ww);
            ok = ok && same;
            fprintf('RNG sub %d N %d chunk %d: rand/randn/preview identical %d\n',sub,N,chunk,same);
        end
    end
end
% discard-by-chunks on a second stream object, then randn == rand whole then randn
s = RandStream('mrg32k3a','Seed',seed); s.Substream = 5;
u = rand(s,1,3999872); z = randn(s,1,4000000);
t = RandStream('mrg32k3a','Seed',seed); t.Substream = 5;
a = 1; N = 3999872;
while a<=N, b = min(a+2^20-1,N); rand(t,1,b-a+1); a = b+1; end
zz = randn(t,1,4000000);
t.Substream = 5;
fprintf('RNG discard-then-randn identical %d; Substream reset to start %d\n',isequal(z,zz), ...
    isequal(u(1:10),rand(t,1,10)));
fprintf('RNG NormalTransform %s\n',s.NormalTransform);
fprintf('RNG all chunk checks identical %d\n',ok);
% 2) LDPC per-codeword vs batch decode, time per codeword
codec = uwld_ldpc_codec('1/2');
rs = RandStream('mrg32k3a','Seed',1);
info = rand(rs,codec.k*4,1)<0.5;
coded = codec.encode(info);
for snr = [1.2 2 4]
    y = (1-2*double(coded))+randn(rs,size(coded))/snr;
    L = 2*snr^2*y;
    tic; d4 = codec.decode(L); t4 = toc;
    d1 = false(size(d4));
    tic;
    for j = 1:4
        d1((j-1)*codec.k+1:j*codec.k) = codec.decode(L((j-1)*codec.n+1:j*codec.n));
    end
    t1 = toc;
    fprintf('LDPC snr %.1f: batch==single %d, info errors %d, batch %.1f ms/cw, single %.1f ms/cw\n', ...
        snr,isequal(d4,d1),nnz(d4~=info),1e3*t4/4,1e3*t1/4);
end
% 3) current replay cost at the 2e6-bit cap (50 Mb/s, 25 fps), 100 frames, 3 methods x 2 apertures
P = 1e-6*(1+0.3*rand(RandStream('mrg32k3a','Seed',2),100,3,2));
rec = struct('bit_rate',5e7);
m0 = memory; tic;
o = uwld_replay_ook(P,(0:99).',638000,[],25,1e-3,rec);
t = toc; m1 = memory;
fprintf('REPLAY 50 Mb/s 2e6 bits/frame 99 frames x 6 groups: %.1f s, total errors %d, MATLAB mem %.0f -> %.0f MB\n', ...
    t,sum(o.total_errors(:)),m0.MemUsedMATLAB/2^20,m1.MemUsedMATLAB/2^20);
end
