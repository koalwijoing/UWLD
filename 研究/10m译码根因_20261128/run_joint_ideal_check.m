function run_joint_ideal_check
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root,out);
q = jsondecode(fileread(fullfile(out,'根因实验协议.json')));
p = jsondecode(fileread(fullfile(root,q.source_study,'验证协议.json')));
which = find(strcmp(q.branches,'truth_current'));
c = p.receiver;
sigma = 0.45;
c.decision_noise_rms_a = sigma*1e-6;
rows = {};
for i=1:numel(q.wave_seeds)
    wave = q.wave_seeds(i);
    seed = q.receive_seeds(i);
    d = load(fullfile(out,sprintf('诊断输入_%d.mat',wave)));
    old = readtable(fullfile(out,sprintf('译码根因_%d.csv',wave)),'TextType','string');
    old = old(abs(old.noise_uA-sigma)<1e-12 & old.branch=="truth_current",:);
    power = repmat(d.pwr(:,which),1,2);
    o = ldpc_root_trace(power,d.frame0,seed,d.valid,p.archive_constraints.fps, ...
        p.archive_constraints.input_w,p.code_rate,c,[0 1]);
    assert(isequal([o.total_errors_ldpc(1),o.codeword_failures(1),o.total_errors_uncoded(1)], ...
        [old.info_errors,old.failed_words,old.pre_errors]));
    rows(end+1,:) = {wave,seed,sigma,mean(power(d.valid,1))*1e6, ...
        o.total_errors_uncoded(2),o.config.coded_bits,o.total_errors_ldpc(2), ...
        o.config.info_bits,o.codeword_failures(2),o.config.codewords}; %#ok<AGROW>
    fprintf('PASS joint ideal, wave %d: %d / %d words with errors\n',wave,o.codeword_failures(2),o.config.codewords);
end
writetable(cell2table(rows,'VariableNames',{'wave_seed','receive_seed','noise_uA','mean_on_uW', ...
    'pre_errors','coded_bits','info_errors','info_bits','failed_words','words'}), ...
    fullfile(out,'0.45uA理想居中且已知接收参数.csv'));
end

