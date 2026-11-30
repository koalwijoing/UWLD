function run_pilot_sensitivity
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root,out);
q = jsondecode(fileread(fullfile(out,'根因实验协议.json')));
p = jsondecode(fileread(fullfile(root,q.source_study,'验证协议.json')));
old = readtable(fullfile(root,q.prior_pair_study,'配对原始结果.csv'),'TextType','string');
wave = q.wave_seeds(1);
which = find(strcmp(q.branches,'constant_mean'));
d = load(fullfile(out,sprintf('诊断输入_%d.mat',wave)));
power = repmat(d.pwr(:,which),1,4);
sigma = 0.40;
c = p.receiver;
c.decision_noise_rms_a = sigma*1e-6;
reference = old(old.wave_seed==wave & abs(old.noise_uA-sigma)<1e-12 & ...
    old.branch=="constant_at_valid_frame_mean",:);
rows = {};
for j=1:height(reference)
    seed = reference.receive_seed(j);
    o = ldpc_root_trace(power,d.frame0,seed,d.valid,p.archive_constraints.fps, ...
        p.archive_constraints.input_w,p.code_rate,c,[0 1 2 3]);
    assert(isequal([o.total_errors_ldpc(1),o.codeword_failures(1),o.total_errors_uncoded(1)], ...
        [reference.info_errors(j),reference.failed_words(j),reference.pre_ldpc_errors(j)]));
    labels = ["production_pilot","exact_levels_and_variance","exact_levels_only","exact_variance_only"];
    for k = 1:numel(labels)
        rows(end+1,:) = {wave,seed,sigma,labels(k),o.total_errors_uncoded(k),o.config.coded_bits, ...
            o.total_errors_ldpc(k),o.config.info_bits,o.codeword_failures(k),o.config.codewords}; %#ok<AGROW>
    end
end
t = cell2table(rows,'VariableNames',{'wave_seed','receive_seed','noise_uA','branch','pre_errors','coded_bits', ...
    'info_errors','info_bits','failed_words','words'});
writetable(t,fullfile(out,'0.40uA导频估计敏感性.csv'));
fprintf('PASS pilot sensitivity: %d matched rows and 3 production baseline matches\n',height(t));
end

