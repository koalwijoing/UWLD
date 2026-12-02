function time_mbps(mode)
% Timing and peak memory of the replay at 100 Mb/s (25 fps, 4e6 bits/frame). One mode per MATLAB process.
addpath('E:\UWLD');
proc = System.Diagnostics.Process.GetCurrentProcess();
peak = @() double(proc.PeakWorkingSet64)/2^20;
sigma = 2e-6;
onW = @(x) 2*sigma*x/0.24;
gen = RandStream('mrg32k3a','Seed',7);
switch mode
    case {'u100','u50old'}
        rate = 1e8; if strcmp(mode,'u50old'), rate = 5e7; end
        x = 3.0+0.9*rand(gen,100,3,2);                 % on/(2 sigma) per frame and group
        P = onW(x);
        proc.Refresh(); before = peak(); tic;
        o = uwld_replay_ook(P,(0:99).',638000,[],25,1e-3,struct('bit_rate',rate));
        t = toc; proc.Refresh(); after = peak();
        q = 0.5*erfc(x(2:end,:,:)/sqrt(2));
        expected = sum(q(:))*o.payload_bits;
        fprintf(['TIME %s: %.0f Mb/s, %d bits/frame, 99 frames x 6 groups: %.1f s; peak working set %.0f -> %.0f MB ' ...
            '(+%.0f MB); errors %d vs Q(on/2sigma) expectation %.0f (ratio %.3f)\n'], mode,rate/1e6, ...
            o.config.bits_per_frame,t,before,after,after-before,sum(o.total_errors(:)),expected, ...
            sum(o.total_errors(:))/expected);
    case 'ldpc100'
        for x = [1.3 1.12]
            P = onW(x*ones(11,1));
            proc.Refresh(); before = peak(); tic;
            o = uwld_replay_ook_ldpc(P,(0:10).',638000,[],25,1e-3,'1/2',struct('bit_rate',1e8));
            t = toc; proc.Refresh(); after = peak();
            fprintf(['TIME ldpc100 on/(2sigma)=%.2f: 10 frames, %d codewords: %.1f s (%.1f ms/codeword), ' ...
                'peak %.0f -> %.0f MB; raw BER %.3g, coded BER %.3g, info BER %.3g, failed codewords %d; ' ...
                '99 frames would be %d codewords, about %.0f s\n'],x,o.config.codewords,t,1e3*t/o.config.codewords, ...
                before,after,sum(o.raw_errors_per_frame(:))/(10*o.config.slot_bits),o.total_ber_uncoded, ...
                o.total_ber_ldpc,o.codeword_failures,floor(99*o.config.slot_bits/o.codec.n), ...
                t/o.config.codewords*floor(99*o.config.slot_bits/o.codec.n));
        end
    case 'session100'
        p = uwld_defaults(); p.turbulence = true; p.frames = 12; p.grid = 144; p.packets = 20000;
        p.bit_rate = 1e8;
        tic; r = uwld_run(p,[],6,true); t1 = toc;
        tic; s = uwld_receiver_session(r,1,"medium",IncludeProtected=true); t2 = toc;
        fprintf('SESSION 100 Mb/s GUI path: uwld_run %.1f s, receiver session %.1f s, %d bits/frame, common frames %d, protected frames %d\n', ...
            t1,t2,s.ook.config.bits_per_frame,nnz(s.included),nnz(s.protected.included));
        fprintf('SESSION common BER per method x aperture: %s; protected BER: %s\n', ...
            mat2str(s.ook.total_ber,3),mat2str(s.protected.ook.total_ber,3));
        tic;
        o = uwld_replay_ook_ldpc(s.power_w(:,1,1),s.frame0,s.seed,s.included,s.fps,s.input_w,'1/2',s.ook.config);
        t3 = toc;
        fprintf('SESSION LDPC button path (method 1, aperture 1): %.1f s, %d codewords, info BER %.3g, net info rate %.4g Mb/s\n', ...
            t3,o.config.codewords,o.total_ber_ldpc,o.info_rate_bps/1e6);
end
end
