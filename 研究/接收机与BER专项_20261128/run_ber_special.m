function run_ber_special(stage)
% 独立验证脚本，输出写在专项研究目录。
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root,'-begin');
q = jsondecode(fileread(fullfile(out,'验证协议.json')));
switch string(stage)
    case "constant"
        validate_frontend(q,out);
        constant_matrix(q,out);
    case "ldpc"
        constant_ldpc(q,out);
    case "archive"
        archive_replay(q,out,root);
    otherwise
        error('指定 constant、ldpc 或 archive。');
end
end

function validate_frontend(q,out)
rows = {};
power = 4.08e-6;
for j=1:numel(q.physical_examples)
    c = rx(q.physical_examples(j));
    [a,s0,s1,d] = uwld_receiver_noise(c,power);
    e = 1.602176634e-19;
    expected = [c.noise_bandwidth_hz*c.thermal_density_a_sqrt_hz^2, ...
        2*e*c.noise_bandwidth_hz*c.apd_gain^2*c.apd_excess_factor* ...
        [c.responsivity_a_w*c.coupling*c.background_power_w,c.dark_current_a, ...
         c.responsivity_a_w*c.coupling*power]];
    actual = [d.thermal_a2,d.background_a2,d.dark_a2,d.signal_a2];
    assert(max(abs(actual-expected))<1e-28);
    assert(abs(a-power*c.responsivity_a_w*c.coupling*c.apd_gain)<1e-18);
    assert(abs(s0^2-sum(expected(1:3)))<1e-28 && abs(s1^2-sum(expected))<1e-28);
    rng_source = RandStream('mt19937ar','Seed',62450+j);
    n = 500000;
    local = [var(s0*randn(rng_source,n,1),1),var(s1*randn(rng_source,n,1),1)];
    f = (0:80)';
    link = uwld_replay_ook(repmat(power,numel(f),1),f,62500+j,[],200,.001,c);
    b = logical(link.preview.tx_bit(:,link.included));
    decision = link.preview.decision_a(:,link.included);
    sampled = reshape(link.preview.rx_a(:,link.included),c.samples_per_bit,[]);
    bit_on = b(:);
    observed = [var(decision(~b),1),var(decision(b)-a,1)];
    waveform = [var(reshape(sampled(:,~bit_on),[],1),1), ...
        var(reshape(sampled(:,bit_on),[],1)-a,1)];
    assert(max(abs(local./[s0^2,s1^2]-1))<.015);
    assert(all(abs(observed./[s0^2,s1^2]-1)<.13));
    assert(all(abs(waveform./(c.samples_per_bit*[s0^2,s1^2])-1)<.09));
    for bit=0:1
        theory=[s0^2,s1^2];
        rows(end+1,:)={string(q.physical_examples(j).name),bit,1e6*a, ... %#ok<AGROW>
            expected(1),expected(2),expected(3),bit*expected(4), ...
            theory(bit+1),local(bit+1),observed(bit+1),waveform(bit+1),c.samples_per_bit};
    end
end
table_out = cell2table(rows,'VariableNames',{'assumption','bit','on_current_uA','thermal_a2', ...
    'background_a2','dark_a2','signal_a2','decision_theory_a2','gaussian_mc_a2', ...
    'replay_decision_a2','replay_waveform_sample_a2','samples_per_bit'});
writetable(table_out,fullfile(out,'物理噪声方差核对.csv'));
fprintf('PASS independent noise terms, 500000 normal samples per level, production preview variance\n');
end

function constant_matrix(q,out)
power = q.constant_power_on_uW(:).'*1e-6;
sigmas = q.constant_noise_rms_uA(:)*1e-6;
f = (0:q.constant_frames)';
rows = {};
stream = RandStream('mt19937ar','Seed',62507);
for i=1:numel(sigmas)
    c = uwld_receiver_settings(struct('decision_noise_rms_a',sigmas(i)));
    theo = .5*erfc(.30*.8*power/(2*sqrt(2)*sigmas(i)));
    assert(max(abs(theo-uwld_ook_midpoint_ber(c,power)))<1e-15);
    for seed = q.constant_receive_seeds(:).'
        experiment = uwld_replay_ook(repmat(power,numel(f),1),f,seed,[],25,.001,c);
        n = experiment.total_payload_bits;
        bits = rand(stream,n,1)>.5;
        noise = randn(stream,n,1)*sigmas(i);
        for j=1:numel(power)
            on = .30*.8*power(j);
            independent_errors = nnz((double(bits)*on+noise>=on/2)~=bits);
            rows(end+1,:) = {power(j)*1e6,sigmas(i)*1e6,seed,theo(j), ...
                independent_errors,experiment.total_errors(j),n}; %#ok<AGROW>
        end
    end
end
T = cell2table(rows,'VariableNames',{'power_on_uW','sigma_uA','seed','analytic_ber', ...
    'known_threshold_errors','pilot_threshold_errors','bits'});
writetable(T,fullfile(out,'恒定功率逐种子.csv'));
[group,U]=findgroups(T(:,{'power_on_uW','sigma_uA','analytic_ber'}));
U.bits=splitapply(@sum,T.bits,group);
U.known_threshold_errors=splitapply(@sum,T.known_threshold_errors,group);
U.pilot_threshold_errors=splitapply(@sum,T.pilot_threshold_errors,group);
U.known_ber=U.known_threshold_errors./U.bits;
U.pilot_ber=U.pilot_threshold_errors./U.bits;
[U.known_ci95_low,U.known_ci95_high] = wilson(U.known_threshold_errors,U.bits);
[U.pilot_ci95_low,U.pilot_ci95_high] = splitapply(@between_seeds,T.pilot_threshold_errors./T.bits,group);
U.known_zero_errors_upper95 = zero_bound(U.known_threshold_errors,U.bits);
ref_se=sqrt(U.analytic_ber.*(1-U.analytic_ber)./U.bits);
assert(height(U)==60);
assert(all(abs(U.known_ber-U.analytic_ber)<6*ref_se+6./U.bits));
writetable(U,fullfile(out,'BER功率噪声汇总.csv'));
fprintf('PASS 60 constant cases, theory and independent known threshold simulation, %d seeds\n', ...
    numel(q.constant_receive_seeds));
end

function constant_ldpc(q,out)
pairs = q.constant_ldpc_power_noise_pairs_uW_uA;
f = (1:q.constant_ldpc_frames)';
rows={};
for j=1:size(pairs,1)
    for seed=q.constant_ldpc_receive_seeds(:).'
        c = uwld_receiver_settings(struct('decision_noise_rms_a',pairs(j,2)*1e-6));
        experiment=uwld_replay_ook_ldpc(repmat(pairs(j,1)*1e-6,numel(f),1), ...
            f,seed,true(size(f)),25,.001,'1/2',c);
        rows(end+1,:) = [{pairs(j,1),pairs(j,2),seed},counts(experiment)]; %#ok<AGROW>
    end
    fprintf('LDPC constant case %d/%d\n',j,size(pairs,1));
end
T = cell2table(rows,'VariableNames',[{'power_on_uW','sigma_uA','seed'},count_names()]);
writetable(T,fullfile(out,'恒定功率LDPC逐种子.csv'));
summary = summarize_ldpc(T,{'power_on_uW','sigma_uA'});
writetable(summary,fullfile(out,'LDPC定功率工作点.csv'));
fprintf('PASS constant LDPC matrix, %d runs\n',height(T));
end

function archive_replay(q,out,root)
d = dir(fullfile(root,'结果',string(q.archive_case_prefix)+"*"));
assert(isscalar(d));
archive_file = fullfile(d.folder,d.name,'仿真结果.mat');
r = uwld_load_results(fileparts(archive_file));
s = uwld_receiver_session(r{1},q.archive_wave_seed_index,'medium');
assert(nnz(s.included)==96 && s.ook.total_payload_bits==3827712);
assert(isequal(s.ook.total_errors(:),[1565384;1555405;1569290]));
ri = find(abs(s.radii_m-q.archive_radius_m)<1e-12,1);
mi = find(s.methods==string(q.archive_alignment),1);
assert(isscalar(ri) && isscalar(mi));
power = s.power_w(:,mi,ri);
selected = s.included_by_method(:,mi,ri);
T = table(s.frame0,s.time_s,power*1e6,s.included,selected, ...
    'VariableNames',{'frame0','time_s','power_on_uW','common_included','selected_method_valid'});
T.reason = repmat("included",height(T),1);
T.reason(~s.included & selected) = "other_method_or_aperture";
T.reason(~selected) = "selected_method_invalid";
T.reason(s.frame0<2 & ~s.included) = "warmup_or_history";
writetable(T,fullfile(out,'10m逐帧功率与排除.csv'));
fprintf('PASS 10 m old replay, 96 frames, 3827712 bits, 1565384 / 1555405 / 1569290 errors\n');
rows = {};
for i = 1:numel(q.archive_noise_rms_uA)+numel(q.physical_examples)
    if i<=numel(q.archive_noise_rms_uA)
        sigma=q.archive_noise_rms_uA(i);
        name=string(sprintf('等效 %.2g µA',sigma));
        c=uwld_receiver_settings(struct('decision_noise_rms_a',sigma*1e-6));
    else
        e=q.physical_examples(i-numel(q.archive_noise_rms_uA));
        name=string(e.name);
        c=rx(e);
        sigma=NaN;
    end
    [~,sigma0,sigma1]=uwld_receiver_noise(c,mean(power(s.included)));
    prediction=mean(uwld_ook_midpoint_ber(c,power(s.included)));
    for seed=q.archive_receive_seeds(:).'
        uncoded=uwld_replay_ook(power,s.frame0,seed,s.included,s.fps,s.input_w,c);
        decoded=uwld_replay_ook_ldpc(power,s.frame0,seed,s.included,s.fps,s.input_w,'1/2',c);
        rows(end+1,:) = [{name,string(c.noise_model),sigma,seed,prediction, ...
            1e6*sigma0,1e6*sigma1,uncoded.total_errors,uncoded.total_payload_bits},counts(decoded)]; %#ok<AGROW>
    end
    fprintf('Archive 10 m %d/%d, %s\n',i,numel(q.archive_noise_rms_uA)+numel(q.physical_examples),name);
    % 逐工作点落盘，后续可检查已完成的计数。
    rows_table=cell2table(rows,'VariableNames',[{'condition','noise_model','sigma_uA','seed', ...
        'conditional_known_midpoint_ber','sigma0_uA','sigma1_uA_at_mean_power','ook_errors','ook_bits'},count_names()]);
    writetable(rows_table,fullfile(out,'10m逐种子回放.csv'));
end
T = rows_table;
keys = {'condition','noise_model'};
U = summarize_ldpc(T,keys);
[g,V]=findgroups(T(:,keys));
V.sigma_uA=splitapply(@(x) x(1),T.sigma_uA,g);
V.analytic_ber=splitapply(@mean,T.conditional_known_midpoint_ber,g);
V.ook_errors=splitapply(@sum,T.ook_errors,g);
V.ook_bits=splitapply(@sum,T.ook_bits,g);
V.ook_ber=V.ook_errors./V.ook_bits;
[V.ook_ci_seed_low,V.ook_ci_seed_high]=splitapply(@between_seeds,T.ook_errors./T.ook_bits,g);
U=innerjoin(U,V,'Keys',keys);
writetable(U,fullfile(out,'10m回放汇总.csv'));
fprintf('PASS archive scenario matrix, %d runs, %d excluded of %d frames\n', ...
    height(T),nnz(~s.included),numel(s.included));
end

function receiver=rx(example)
receiver=uwld_receiver_settings(example);
receiver.noise_model='physical';
receiver=uwld_receiver_settings(receiver);
end

function values=counts(x)
values={x.total_errors_uncoded,x.config.coded_bits,x.total_errors_ldpc, ...
    x.config.info_bits,x.codeword_failures,x.config.codewords};
end

function names=count_names()
names={'coded_errors','coded_bits','info_errors','info_bits','failed_codewords','codewords'};
end

function U=summarize_ldpc(T,keys)
[g,U]=findgroups(T(:,keys));
for key=count_names()
    name=key{1};
    U.(name)=splitapply(@sum,T.(name),g);
end
U.hard_ber=U.coded_errors./U.coded_bits;
U.info_ber=U.info_errors./U.info_bits;
U.word_failure_rate=U.failed_codewords./U.codewords;
[U.info_ci_seed_low,U.info_ci_seed_high]=splitapply(@between_seeds,T.info_errors./T.info_bits,g);
[U.word_ci_seed_low,U.word_ci_seed_high]=splitapply(@between_seeds,T.failed_codewords./T.codewords,g);
end

function [lo,hi]=between_seeds(values)
n=numel(values);
if n<2, lo=NaN; hi=NaN; return; end
df=n-1;
d=betaincinv(.05,df/2,.5);
width=sqrt(df*(1/d-1))*std(values,0)/sqrt(n);
if width==0
    % 常数计数只能说明此样本未显示种子差异，禁止输出零宽精度结论。
    lo=NaN; hi=NaN;
else
    lo=max(0,mean(values)-width); hi=min(1,mean(values)+width);
end
end

function [lo,hi]=wilson(k,n)
z=1.959963984540054;
p=k./n;
center=(p+z^2./(2*n))./(1+z^2./n);
width=z*sqrt(p.*(1-p)./n+z^2./(4*n.^2))./(1+z^2./n);
lo=max(0,center-width); hi=min(1,center+width);
end

function bound=zero_bound(k,n)
bound=nan(size(k));
bound(k==0)=-expm1(log(.05)./n(k==0));
end
