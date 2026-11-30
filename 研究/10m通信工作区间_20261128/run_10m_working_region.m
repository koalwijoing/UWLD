function run_10m_working_region(stage, waveIndex)
% 从归档光场复核通信，阶段 prepare / replay / summarize。
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root);
q = jsondecode(fileread(fullfile(out,'验证协议.json')));
switch stage
    case 'prepare'
        prepare(root,out,q);
    case 'replay'
        replay(out,q,waveIndex);
    case 'summarize'
        summarize(out,q);
    otherwise
        error('UWLD:WorkRegionStage','未知的验证阶段。');
end
end

function prepare(root,out,q)
data = uwld_load_results(fullfile(root,q.archive_case));
assert(isscalar(data),'需要单个子谐波设置。');
r = data{1};
assert(isequal(r.wave_seeds(:),q.wave_seeds(:)));
keys = fieldnames(q.archive_constraints);
for i = 1:numel(keys)
    name = keys{i};
    expected = q.archive_constraints.(name);
    actual = r.parameters.(name);
    if isnumeric(expected)
        assert(isequal(size(actual),size(expected)) && ...
            all(abs(actual-expected) <= 8*eps(abs(expected)),'all'), ...
            '归档参数不符 %s',name);
    else
        assert(isequal(actual,expected),'归档参数不符 %s',name);
    end
end
for i = 1:numel(q.wave_seeds)
    s = uwld_current_replay_data(r,i,string(q.dose),q.radius_m);
    method = find(s.methods==string(q.method));
    assert(isscalar(method) && s.seed==q.wave_seeds(i));
    assert(all(abs(s.frame_duration_s-1/s.fps)<1e-9));
    power_w = s.power_w(:,method);
    selected = s.included_by_method(:,method);
    included = s.included;
    assert(all(selected(included) & isfinite(power_w(included)) & power_w(included)>=0));
    assert(all(~included(s.frame0<2)));
    selectedRows = s.rows(s.rows.method==string(q.method),:);
    assert(isequal(selectedRows.frame,s.frame0));
    frame0 = s.frame0;
    wave_seed = repmat(s.seed,numel(frame0),1);
    t = table(wave_seed,frame0,s.time_s,power_w*1e6,included,selected, ...
        selectedRows.comparison_exclusion_reason, ...
        'VariableNames',{'wave_seed','frame0','time_s','power_on_uW','included','selected_valid','reason'});
    writetable(t,fullfile(out,sprintf('逐帧功率_%d.csv',s.seed)));
    save(fullfile(out,sprintf('回放输入_%d.mat',s.seed)), ...
        'power_w','frame0','included');
    fprintf('PASS archived field %d; %d/%d common, %d/%d selected\n', ...
        s.seed,nnz(included),numel(included),nnz(selected),numel(selected));
end
end

function replay(out,q,index)
validateattributes(index,{'double'},{'integer','scalar','>=',1,'<=',numel(q.wave_seeds)});
wave = q.wave_seeds(index);
s = load(fullfile(out,sprintf('回放输入_%d.mat',wave)));
fps = q.archive_constraints.fps;
txOn = q.archive_constraints.input_w;
validPower = s.power_w(s.included)*1e6;
rows = {};
frames = cell(numel(q.noise_rms_uA),numel(q.receive_seeds));
for i = 1:numel(q.noise_rms_uA)
    noise = q.noise_rms_uA(i);
    config = q.receiver;
    config.decision_noise_rms_a = noise*1e-6;
    analytic = uwld_ook_midpoint_ber(uwld_receiver_settings(config),s.power_w(s.included));
    for j = 1:numel(q.receive_seeds)
        seed = q.receive_seeds(j)+(index-1)*q.receive_seed_stride;
        ook = uwld_replay_ook(s.power_w,s.frame0,seed,s.included,fps,txOn,config);
        ldpc = uwld_replay_ook_ldpc(s.power_w,s.frame0,seed,s.included,fps,txOn,q.code_rate,config);
        errors = ook.errors(s.included);
        assert(sum(errors)==ook.total_errors && ...
            ook.total_payload_bits==ook.payload_bits*nnz(s.included));
        assert(ldpc.config.info_bits*2==ldpc.config.coded_bits && ...
            ldpc.config.codewords*ldpc.codec.n==ldpc.config.coded_bits && ...
            ldpc.codeword_failures <= ldpc.config.codewords);
        rows(end+1,:) = {wave,seed,noise,nnz(s.included),min(validPower),mean(validPower),max(validPower), ...
            ook.total_errors,ook.total_payload_bits,mean(analytic), ...
            ldpc.total_errors_uncoded,ldpc.config.coded_bits,ldpc.total_errors_ldpc,ldpc.config.info_bits, ...
            ldpc.codeword_failures,ldpc.config.codewords}; %#ok<AGROW>
        f = numel(validPower);
        frames{i,j} = table(repmat(wave,f,1),repmat(seed,f,1),repmat(noise,f,1), ...
            s.frame0(s.included),validPower,errors,repmat(ook.payload_bits,f,1),analytic, ...
            'VariableNames',{'wave_seed','receive_seed','noise_uA','frame0','power_on_uW','ook_errors','ook_bits','analytic_ber'});
    end
    fprintf('Wave %d, RMS %.3g uA: completed %d receive seeds\n',wave,noise,numel(q.receive_seeds));
end
names = {'wave_seed','receive_seed','noise_uA','valid_frames','power_min_uW','power_mean_uW','power_max_uW', ...
    'ook_errors','ook_bits','analytic_ber','pre_ldpc_errors','coded_bits','info_errors','info_bits','failed_words','words'};
t = cell2table(rows,'VariableNames',names);
writetable(t,fullfile(out,sprintf('逐种子回放_%d.csv',wave)));
writetable(vertcat(frames{:}),fullfile(out,sprintf('逐帧误码_%d.csv',wave)));
fprintf('PASS wave %d; %d runs\n',wave,height(t));
end

function summarize(out,q)
t = read_cohort(out,q.wave_seeds,'逐种子回放');
f = read_cohort(out,q.wave_seeds,'逐帧误码');
p = read_cohort(out,q.wave_seeds,'逐帧功率');
assert(height(t)==numel(q.wave_seeds)*numel(q.receive_seeds)*numel(q.noise_rms_uA));
assert(height(unique(t(:,{'wave_seed','receive_seed','noise_uA'})))==height(t));
assert(numel(unique(t.receive_seed))==numel(q.wave_seeds)*numel(q.receive_seeds));
assert(sum(t.ook_errors)==sum(f.ook_errors) && sum(t.ook_bits)==sum(f.ook_bits));
assert(all(isfinite(f.power_on_uW) & f.power_on_uW>=0));
writetable(t,fullfile(out,'逐种子回放.csv'));
writetable(f,fullfile(out,'逐帧误码.csv'));
writetable(p,fullfile(out,'逐帧功率与排除.csv'));
byWave = rates(t,{'wave_seed','noise_uA'});
writetable(byWave,fullfile(out,'各波动种子工作区间.csv'));
allWaves = rates(t,{'noise_uA'});
for field = ["ook_ber","info_ber","word_error_rate"]
    [g,noise] = findgroups(byWave.noise_uA);
    assert(isequal(noise,allWaves.noise_uA));
    allWaves.(field+"_wave_min") = splitapply(@min,byWave.(field),g);
    allWaves.(field+"_wave_max") = splitapply(@max,byWave.(field),g);
end
writetable(allWaves,fullfile(out,'10m工作区间汇总.csv'));
f.power_bin = discretize(f.power_on_uW,[q.power_bin_lower_uW(:);Inf]);
assert(all(isfinite(f.power_bin)));
[g,bins] = findgroups(f(:,{'wave_seed','noise_uA','power_bin'}));
bins.lower_uW = q.power_bin_lower_uW(bins.power_bin);
upper = [q.power_bin_lower_uW(2:end);Inf];
bins.upper_uW = upper(bins.power_bin);
bins.frame_receive_observations = splitapply(@numel,f.frame0,g);
bins.ook_errors = splitapply(@sum,f.ook_errors,g);
bins.ook_bits = splitapply(@sum,f.ook_bits,g);
bins.ook_ber = bins.ook_errors./bins.ook_bits;
assert(sum(bins.ook_bits)==sum(t.ook_bits));
writetable(bins,fullfile(out,'功率分档与OOK误码.csv'));
fprintf('PASS %d replay rows, %d frame observations, %d optical frame rows\n',height(t),height(f),height(p));
end

function t = read_cohort(out,seeds,stem)
parts = cell(numel(seeds),1);
for i = 1:numel(seeds)
    parts{i} = readtable(fullfile(out,sprintf('%s_%d.csv',stem,seeds(i))),'TextType','string');
    assert(all(parts{i}.wave_seed==seeds(i)));
end
t = vertcat(parts{:});
end

function t = rates(input,keys)
[g,t] = findgroups(input(:,keys));
for field = ["ook_errors","ook_bits","pre_ldpc_errors","coded_bits","info_errors","info_bits","failed_words","words"]
    t.(field) = splitapply(@sum,input.(field),g);
end
t.ook_ber = t.ook_errors./t.ook_bits;
t.pre_ldpc_ber = t.pre_ldpc_errors./t.coded_bits;
t.info_ber = t.info_errors./t.info_bits;
t.word_error_rate = t.failed_words./t.words;
end

