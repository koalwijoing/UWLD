function run_root_cause(index)
out = fileparts(mfilename('fullpath'));
addpath(out);
root = fileparts(fileparts(out));
addpath(root);
q = jsondecode(fileread(fullfile(out,'根因实验协议.json')));
p = jsondecode(fileread(fullfile(root,q.source_study,'验证协议.json')));
previous = readtable(fullfile(root,q.prior_pair_study,'配对原始结果.csv'),'TextType','string');
wave = q.wave_seeds(index);
receiverSeed = q.receive_seeds(index);
d = load(fullfile(out,sprintf('诊断输入_%d.mat',wave)));
arms = string(q.branches(:));
assert(size(d.pwr,2)==numel(arms));
stats = {};
wordTables = cell(numel(q.noise_uA),numel(arms));
for i=1:numel(q.noise_uA)
    sigma = q.noise_uA(i);
    c = p.receiver;
    c.decision_noise_rms_a = 1e-6*sigma;
    fps = p.archive_constraints.fps;
    tx = p.archive_constraints.input_w;
    exact = arms=="constant_exact_receiver";
    o = ldpc_root_trace(d.pwr,d.frame0,receiverSeed,d.valid,fps,tx,p.code_rate,c,exact);
    raw = uwld_replay_ook(d.pwr,d.frame0,receiverSeed,d.valid,fps,tx,c);
    un = raw.total_errors;
    % 本支路仅校验LDPC软判决。未编码的导频判决值不填入。
    un(exact) = NaN;
    old = previous(previous.wave_seed==wave & previous.receive_seed==receiverSeed & ...
        abs(previous.noise_uA-sigma)<1e-12,:);
    cols = [1 find(arms=="constant_mean",1)];
    oldArms = ["dynamic","constant_at_valid_frame_mean"];
    for j = 1:numel(cols)
        a = cols(j);
        prev = old(old.branch==oldArms(j),:);
        have = [un(a),raw.total_payload_bits,o.total_errors_uncoded(a),o.config.coded_bits, ...
            o.total_errors_ldpc(a),o.config.info_bits,o.codeword_failures(a),o.config.codewords];
        assert(isequal(have,[prev.ook_errors,prev.ook_bits,prev.pre_ldpc_errors,prev.coded_bits, ...
            prev.info_errors,prev.info_bits,prev.failed_words,prev.words]));
    end
    kept = d.frame0(d.valid);
    isDeep = d.deep(d.valid);
    nWords = o.config.codewords;
    wordIndex = (1:nWords).';
    frameFirstSlot = (0:numel(kept)-1)*o.config.slot_bits+1;
    frameLastSlot = frameFirstSlot+o.config.slot_bits-1;
    wordLastSlot = wordIndex*o.config.ldpc_n;
    wordFirstSlot = wordLastSlot-o.config.ldpc_n+1;
    span = max(0,min(wordLastSlot,frameLastSlot)-max(wordFirstSlot,frameFirstSlot)+1);
    firstFrame = kept(ceil(wordFirstSlot/o.config.slot_bits));
    lastFrame = kept(ceil(wordLastSlot/o.config.slot_bits));
    assert(all(sum(span,2)==o.config.ldpc_n));
    actualDeepBits = sum(span(:,isDeep),2);
    for a=1:numel(arms)
        stats(end+1,:) = {wave,receiverSeed,sigma,arms(a),mean(1e6*d.pwr(d.valid,a)), ...
            min(1e6*d.pwr(d.valid,a)),un(a),raw.total_payload_bits,o.total_errors_uncoded(a),o.config.coded_bits, ...
            o.total_errors_ldpc(a),o.config.info_bits,o.codeword_failures(a),nWords}; %#ok<AGROW>
        errs = o.trace_info_errors(:,a);
        pre = o.trace_hard_errors(:,a);
        assert(sum(errs)==o.total_errors_ldpc(a) && nnz(errs)==o.codeword_failures(a) && ...
            sum(pre)==o.total_errors_uncoded(a));
        wordTables{i,a} = table(repmat(wave,nWords,1),repmat(receiverSeed,nWords,1), ...
            repmat(sigma,nWords,1),repmat(arms(a),nWords,1),wordIndex,firstFrame,lastFrame, ...
            actualDeepBits,pre,errs,'VariableNames',{'wave_seed','receive_seed','noise_uA','branch', ...
            'word','first_frame0','last_frame0','bits_in_original_deep_frames','pre_errors','info_errors'});
    end
    fprintf('PASS %d / %.2g uA: archived dynamic and constant counts exactly reproduced\n',wave,sigma);
end
t = cell2table(stats,'VariableNames',{'wave_seed','receive_seed','noise_uA','branch','mean_uW','min_uW', ...
    'ook_errors','ook_bits','pre_errors','coded_bits','info_errors','info_bits','failed_words','words'});
writetable(t,fullfile(out,sprintf('译码根因_%d.csv',wave)));
writetable(vertcat(wordTables{:}),fullfile(out,sprintf('码字根因_%d.csv',wave)));
fprintf('PASS root cause outputs saved: %d communication arms\n',height(t));
end

