function check_stage_fps(root,output)
% 101 m 固定光轴，前 0.40 s 的时采样敏感性。共同时刻使用相同噪声和比特。
addpath(root,'-begin');
low = load(fullfile(output,'101m_dynamic_raw.mat'),'r');
p = low.r.parameters;
p.fps = 100;
p.frames = 41;
high = uwld_run(p);
T = low.r.waves{1}.metrics(1:11,:);
U = high.waves{1}.metrics;
shared = 1:4:41;
assert(max(abs(U.time_s(shared)-T.time_s))<1e-13);
ch = uwld_current_replay_data(high,1,"medium");
profile = uwld_replay_channel(high,1,ch);
args = {674203,true(11,1),p.fps,p.input_w,p,"OOK","None",p.bit_rate,1};
a = uwld_replay_modem(T.aperture1_ballistic_w,T.aperture1_scatter_w,T.frame, ...
    args{:},ScatterDelay=profile.delay{1});
b = uwld_replay_modem(U.aperture1_ballistic_w(shared),U.aperture1_scatter_w(shared),T.frame, ...
    args{:},ScatterDelay=profile.delay{1});
c = uwld_replay_modem(U.aperture1_ballistic_w,U.aperture1_scatter_w,U.frame, ...
    674203,true(41,1),p.fps,p.input_w,p,"OOK","None",p.bit_rate,1, ...
    ScatterDelay=profile.delay{1});
checks = table(T.time_s,T.aperture1_joint_w,U.aperture1_joint_w(shared), ...
    a.bit_errors,b.bit_errors, ...
    'VariableNames',{'time_s','power_25fps_w','power_100fps_w','errors_25fps','errors_100fps_paired'});
writetable(checks,fullfile(output,'101m_fps_paired.csv'));
writetable(U,fullfile(output,'101m_100fps_frames.csv'));
summary = table([25;100;100],[11;11;41],[a.total_bit_errors;b.total_bit_errors;c.total_bit_errors], ...
    [a.bit_count;b.bit_count;c.bit_count],[a.ber;b.ber;c.ber], ...
    [min(T.aperture1_joint_w);min(U.aperture1_joint_w(shared));min(U.aperture1_joint_w)], ...
    'VariableNames',{'fps','frames','bit_errors','bits','ber','min_power_w'});
writetable(summary,fullfile(output,'101m_fps_summary.csv'));
fprintf('FPS CHECK complete, paired max power difference %.12g W\n', ...
    max(abs(checks.power_25fps_w-checks.power_100fps_w)));
end
