function limits_check()
% 放宽距离、功率、窗口上限后的核对：
% a 旧范围内输出与改前 uwld_run 逐位相同；b 200 m、1000 m、1000 W、2 m 窗口可运行；
% c 接收面束半径超过半窗口时报错；d 新上限之外仍报错；e 200 m 结果上的 100 Mb/s 调制编码回放。
prod = 'E:\UWLD';
root = 'C:\Users\qq226\AppData\Local\Temp\aud\modem';
baseDir = fullfile(root,'base_run');            % 只含改前的 uwld_run.m
addpath(prod);
ok = true;
deep = uwld_defaults();
deep.wavelength_m = 450e-9; deep.waist_m = 0.05; deep.window_m = 0.2; deep.grid = 288;
deep.absorption = 0.04; deep.scattering = 0.01; deep.main_radius_m = 0.05;
deep.comparison_radius_m = 0.025; deep.fov_deg = 10; deep.turbulence = false; deep.frames = 1;
deep.packets = 8192; deep.distance_m = 100;
% ---- a regression inside the old range
gui = uwld_defaults(); gui.turbulence = true; gui.frames = 4; gui.grid = 96; gui.layers = 20;
gui.packets = 4096; gui.directions = 8;
cases = {'GUI default 5 m, turbulence, 96^2, 4 frames',gui; '100 m deep-sea static, 288^2',deep};
for q = 1:size(cases,1)
    A = run_with(baseDir,cases{q,2});
    B = run_with('',cases{q,2});
    same = isequaln(rmfield(A,{'execution','source_version'}),rmfield(B,{'execution','source_version'}));
    ok = ok && same;
    fprintf('REGRESSION %s: identical to pre-change uwld_run %d\n',cases{q,1},same);
end
% ---- b new ranges
d200 = deep; d200.distance_m = 200; d200.window_m = 0.3; d200.input_w = 200; d200.packets = 20000;
tic; r200 = uwld_run(d200,[],0,true); t = toc;
report('200 m deep-sea static, 200 W, window 0.3 m',r200,t);
t200 = d200; t200.turbulence = true; t200.frames = 2; t200.chi_t = 1e-7; t200.layers = 160;
tic; rt = uwld_run(t200,[],0,true); t = toc;
report('200 m, turbulence chiT=1e-7, 2 frames',rt,t);
d1k = deep; d1k.distance_m = 1000; d1k.window_m = 0.4; d1k.input_w = 1000;
tic; r1k = uwld_run(d1k,[],0,true); t = toc;
report('1000 m deep-sea static, 1000 W, window 0.4 m',r1k,t);
w2 = deep; w2.distance_m = 300; w2.window_m = 2; w2.grid = 576; w2.waist_m = 0.1; w2.mie = false;
w2.main_radius_m = 0.1; w2.comparison_radius_m = 0.05;
tic; rw = uwld_run(w2,[],0,true); t = toc;
report('300 m, window 2 m, grid 576 (dx 3.47 mm), waist 0.1 m, no scattering',rw,t);
% ---- c beam-window guard
bad = uwld_defaults(); bad.distance_m = 100;
try
    uwld_run(bad,[],0,true);
    fprintf('GUARD 100 m with default 0.8 mm waist and 24 mm window: NOT rejected\n'); ok = false;
catch err
    fprintf('GUARD 100 m with default 0.8 mm waist and 24 mm window: rejected, id %s\n',err.identifier);
    ok = ok && strcmp(err.identifier,'UWLD:BeamWindow');
end
% ---- d beyond the new limits
for item = {{'distance_m',1000.5},{'input_w',1000.5},{'window_m',2.01}}
    p = deep; p.(item{1}{1}) = item{1}{2};
    try
        uwld_run(p,[],0,true);
        fprintf('LIMIT %s = %g: NOT rejected\n',item{1}{1},item{1}{2}); ok = false;
    catch err
        fprintf('LIMIT %s = %g: rejected (%s)\n',item{1}{1},item{1}{2},err.identifier);
    end
end
% ---- e 100 Mb/s modulation and coding on the 200 m result (main 50 mm aperture)
combos = ["OOK","None"; "4-PAM","RS"; "16-PPM","LDPC"; "DCO-OFDM","Turbo"; "DCO-OFDM-16QAM","LDPC"];
for q = 1:size(combos,1)
    tic; x = uwld_modem_replay(r200,1,combos(q,1),combos(q,2),1e8,2,671281); t = toc;
    fprintf(['MODEM200 %-15s %-5s 100 Mb/s net: line %.4g Mb/s, sample %.4g MS/s, taps %d, rms delay %.3g ps, ' ...
        'rx mean %.4g mW, channel BER %.3g, info BER %.3g, %.1f s\n'],combos(q,1),combos(q,2), ...
        x.line_rate_bps/1e6,x.sample_rate_hz/1e6,numel(x.tap_power_w),1e12*x.rms_delay_s, ...
        1e3*x.rx_mean_w,x.coded_ber,x.ber,t);
end
x = uwld_cir_replay(r200,1,"OOK",1e8);
fprintf('CIR200 existing OOK CIR replay at 100 Mb/s: BER %.3g over %d bits, taps %d\n',x.ber,x.bit_count,numel(x.tap_power_w));
fprintf('LIMITS all checks pass %d\n',ok);
end

function r = run_with(folder,p)
if ~isempty(folder), addpath(folder,'-begin'); end
clear('uwld_run');
w = which('uwld_run');
if ~isempty(folder), assert(strcmpi(fileparts(w),folder)); else, assert(strcmpi(fileparts(w),'E:\UWLD')); end
r = uwld_run(p,[],0,true);
if ~isempty(folder), rmpath(folder); end
clear('uwld_run');
end

function report(name,r,t)
p = r.parameters;
m = r.waves{1}.metrics;
wave = mean(m.aperture1_ballistic_w);
fprintf(['RUN %s: %.1f s; beam radius %.4g mm; extinction %.3e; analytic ballistic main %.4e W, ' ...
    'wave-integrated %.4e W (ratio %.4f); scatter %.3e W; window-power error %.2e\n'], name,t, ...
    1e3*r.gaussian_radius_m,r.extinction_factor,r.analytic_ballistic_w(1),wave, ...
    wave/r.analytic_ballistic_w(1),mean(m.aperture1_scatter_w),r.series{1}.max_unattenuated_power_error_rel);
if p.turbulence
    fprintf('RUN %s: scintillation main %.4g\n',name,r.series{1}.scintillation(1));
end
end
