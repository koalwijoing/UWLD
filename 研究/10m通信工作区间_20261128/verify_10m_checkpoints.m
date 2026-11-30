function verify_10m_checkpoints
d = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(d)));
q = jsondecode(fileread(fullfile(d,'验证协议.json')));
t = readtable(fullfile(d,'逐种子回放.csv'));
checks = [645810,0.30;645811,0.40;645812,0.45];
for i = 1:size(checks,1)
    wave = checks(i,1);
    noise = checks(i,2);
    row = t(t.wave_seed==wave & abs(t.noise_uA-noise)<1e-12,:);
    row = row(1,:);
    s = load(fullfile(d,sprintf('回放输入_%d.mat',wave)));
    c = q.receiver;
    c.decision_noise_rms_a = noise*1e-6;
    fps = q.archive_constraints.fps;
    input = q.archive_constraints.input_w;
    o = uwld_replay_ook(s.power_w,s.frame0,row.receive_seed,s.included,fps,input,c);
    l = uwld_replay_ook_ldpc(s.power_w,s.frame0,row.receive_seed,s.included,fps,input,q.code_rate,c);
    assert(isequal([o.total_errors,o.total_payload_bits,l.total_errors_uncoded,l.config.coded_bits, ...
        l.total_errors_ldpc,l.config.info_bits,l.codeword_failures,l.config.codewords], ...
        [row.ook_errors,row.ook_bits,row.pre_ldpc_errors,row.coded_bits, ...
        row.info_errors,row.info_bits,row.failed_words,row.words]));
    fprintf('PASS checkpoint %d / %.3g uA: exact replay counts\n',wave,noise);
end
end

