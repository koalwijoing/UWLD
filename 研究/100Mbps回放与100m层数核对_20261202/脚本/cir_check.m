function cir_check()
% 研究面板的 CIR 回放（uwld_cir_replay）在 100 Mb/s 下能否运行：界面默认 5 m 算例，含普通 MC 到达光程。
addpath('E:\UWLD');
p = uwld_defaults(); p.packets = 20000; p.bit_rate = 1e8;
r = uwld_run(p,[],0,true);
for rate = [1e6 1e8]
    for modulation = ["OOK","2-PPM"]
        tic; x = uwld_cir_replay(r,1,modulation,rate); t = toc;
        fprintf('CIR %-5s %3.0f Mb/s: %d bits, BER %.3g, rms delay %.3g ns, taps %d, %.2f s\n', ...
            modulation,rate/1e6,x.bit_count,x.ber,x.rms_delay_s*1e9,numel(x.tap_power_w),t);
    end
end
end
