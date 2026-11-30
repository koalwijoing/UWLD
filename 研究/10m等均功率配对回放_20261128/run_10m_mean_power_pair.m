function run_10m_mean_power_pair(stage, waveIndex)
% 对同一份10 m归档进行动态功率与等平均功率配对回放。
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root);
q = jsondecode(fileread(fullfile(out,'配对协议.json')));
old = fullfile(root,q.prior_study);
original = jsondecode(fileread(fullfile(old,'验证协议.json')));
assert(isequal(original.wave_seeds(:),q.waves(:)) && all(ismember(q.noise_uA,original.noise_rms_uA)));
switch stage
    case 'run'
        run_wave(out,old,q,original,waveIndex);
    case 'summarize'
        summarize(out,old,q,original);
    otherwise
        error('UWLD:MeanPowerStage','未知阶段');
end
end

function run_wave(out,old,q,original,i)
validateattributes(i,{'numeric'},{'scalar','integer','>=',1,'<=',numel(q.waves)});
wave = q.waves(i);
s = load(fullfile(old,sprintf('回放输入_%d.mat',wave)));
historical = readtable(fullfile(old,'逐种子回放.csv'));
frame = readtable(fullfile(old,sprintf('逐帧功率_%d.csv',wave)));
valid = s.included;
assert(isequal(frame.frame0,s.frame0) && isequal(logical(frame.included),valid));
assert(all(abs(s.power_w(valid)*1e6-frame.power_on_uW(valid))<1e-12));
pattern = s.power_w;
pattern(valid) = mean(s.power_w(valid));
power = [s.power_w, pattern];
assert(abs(sum(power(valid,1))-sum(power(valid,2)))<64*eps(sum(power(valid,1))));
rxSeeds = q.receiver_seeds_by_wave(i,:);
rows = {};
for noise = q.noise_uA(:).'
    c = original.receiver;
    c.decision_noise_rms_a = noise*1e-6;
    expectedThresholdShift = ...
        (power(valid,2)-power(valid,1))*c.responsivity_a_w*c.coupling/2;
    for seed = rxSeeds
        fps = original.archive_constraints.fps;
        txOn = original.archive_constraints.input_w;
        o = uwld_replay_ook(power,s.frame0,seed,valid,fps,txOn,c);
        l = uwld_replay_ook_ldpc(power,s.frame0,seed,valid,fps,txOn,original.code_rate,c);
        assert(isequal(o.included,valid) && isequal(l.included,valid));
        assert(all(abs(diff(o.threshold_a(valid,:),1,2)-expectedThresholdShift)<1e-17), ...
            '共享导频噪声的门限差与功率变化不符');
        assert(o.total_payload_bits==nnz(valid)*o.payload_bits);
        prev = historical(historical.wave_seed==wave & historical.receive_seed==seed & ...
            abs(historical.noise_uA-noise)<1e-12,:);
        assert(isscalar(prev.wave_seed) && prev.valid_frames==nnz(valid));
        assert(isequal(counts(o,l,1),[prev.ook_errors,prev.ook_bits,prev.pre_ldpc_errors,prev.coded_bits, ...
            prev.info_errors,prev.info_bits,prev.failed_words,prev.words]),'动态组与原回放不符');
        for b = 1:numel(q.branches)
            rows(end+1,:) = [{wave,seed,noise,string(q.branches{b}),nnz(valid), ...
                mean(power(valid,b))*1e6,min(power(valid,b))*1e6},num2cell(counts(o,l,b))]; %#ok<AGROW>
        end
    end
    fprintf('PASS wave %d / %.3g uA: %d matched pairs, exact dynamic baseline\n',wave,noise,numel(rxSeeds));
end
t = cell2table(rows,'VariableNames',{'wave_seed','receive_seed','noise_uA','branch', ...
    'valid_frames','mean_power_uW','min_power_uW','ook_errors','ook_bits','pre_ldpc_errors', ...
    'coded_bits','info_errors','info_bits','failed_words','words'});
writetable(t,fullfile(out,sprintf('配对原始结果_%d.csv',wave)));
fprintf('PASS wave %d: %d observations saved\n',wave,height(t));
end

function n = counts(o,l,b)
n = [o.total_errors(b),o.total_payload_bits,l.total_errors_uncoded(b),l.config.coded_bits, ...
    l.total_errors_ldpc(b),l.config.info_bits,l.codeword_failures(b),l.config.codewords];
end

function summarize(out,old,q,original)
parts = cell(numel(q.waves),1);
masks = cell(numel(q.waves),1);
for i = 1:numel(q.waves)
    wave = q.waves(i);
    parts{i} = readtable(fullfile(out,sprintf('配对原始结果_%d.csv',wave)),'TextType','string');
    f = readtable(fullfile(old,sprintf('逐帧功率_%d.csv',wave)),'TextType','string');
    assert(all(f.wave_seed==wave) && height(f)==original.archive_constraints.frames);
    assert(all(parts{i}.valid_frames==nnz(f.included)));
    masks{i} = table(wave,height(f),nnz(f.included),nnz(f.reason=="warmup"), ...
        nnz(f.reason=="aperture_outside_window"),nnz(f.reason=="other_method"), ...
        'VariableNames',{'wave_seed','frames','valid','warmup','selected_aperture_outside','other_method'});
end
t = vertcat(parts{:});
m = vertcat(masks{:});
assert(all(m.valid+m.warmup+m.selected_aperture_outside+m.other_method==m.frames));
keys = {'wave_seed','receive_seed','noise_uA'};
a = sortrows(t(t.branch==string(q.branches{1}),:),keys);
b = sortrows(t(t.branch==string(q.branches{2}),:),keys);
assert(height(a)==numel(q.noise_uA)*numel(q.receiver_seeds_by_wave));
assert(height(unique(a(:,keys)))==height(a) && isequal(a(:,keys),b(:,keys)));
assert(isequal(a(:,{'valid_frames','ook_bits','coded_bits','info_bits','words'}), ...
    b(:,{'valid_frames','ook_bits','coded_bits','info_bits','words'})));
assert(all(abs(a.mean_power_uW-b.mean_power_uW)<1e-12));
p = a(:,keys);
p.dynamic_minus_constant_ook_ber = (a.ook_errors-b.ook_errors)./a.ook_bits;
p.dynamic_minus_constant_ldpc_ber = (a.info_errors-b.info_errors)./a.info_bits;
p.dynamic_minus_constant_failed_words = a.failed_words-b.failed_words;
writetable(t,fullfile(out,'配对原始结果.csv'));
writetable(p,fullfile(out,'逐对差值.csv'));
writetable(m,fullfile(out,'有效与排除帧.csv'));
writetable(rates(t,{'wave_seed','noise_uA','branch'}),fullfile(out,'按光场汇总.csv'));
writetable(rates(t,{'noise_uA','branch'}),fullfile(out,'四档配对汇总.csv'));
fprintf('PASS %d pairs; common %d / %d optical frames\n',height(a),sum(m.valid),sum(m.frames));
end

function t = rates(raw,keys)
[g,t] = findgroups(raw(:,keys));
for name = ["ook_errors","ook_bits","pre_ldpc_errors","coded_bits","info_errors","info_bits","failed_words","words"]
    t.(name) = splitapply(@sum,raw.(name),g);
end
t.ook_ber = t.ook_errors./t.ook_bits;
t.ldpc_ber = t.info_errors./t.info_bits;
t.word_error_rate = t.failed_words./t.words;
end

