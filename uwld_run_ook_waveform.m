function folder = uwld_run_ook_waveform()
% 用 6F 已归档的三种孔径时序比较未编码 NRZ-OOK 的两种接收判决。
root = fileparts(mfilename('fullpath'));
archive = fullfile(root,'结果','跟踪与OOK_20261124_163846_486_tpd316f054_e1ba_455c_a097_b56e897af984');
csv = fullfile(archive,'逐帧跟踪与BER.csv');
sourceProtocol = fullfile(archive,'运行协议.json');
original = jsondecode(fileread(sourceProtocol,Encoding="UTF-8"));
sourceEntry = original.output_versions(strcmp({original.output_versions.file},'逐帧跟踪与BER.csv'));
csvHash = sha256(csv);
assert(strcmp(original.status,'complete') && isscalar(sourceEntry) && ...
    strcmp(sourceEntry.sha256,csvHash),'跟踪输入的完成状态或 SHA256 核对失败。');

cfg = struct('level',6,'seeds',638000:638004,'radii_m',[0.00055,0.003], ...
    'methods',["fixed","ideal","delayed"],'duration_per_frame_s',0.04, ...
    'bit_rate',1e6,'samples_per_bit',4,'pilot_bits',128,'demo_frame',50, ...
    'base_bit_noise_seed',817001,'tx_on_w',original.tx_on_w, ...
    'tx_off_w',0,'responsivity_a_w',original.detector.responsivity_a_w, ...
    'coupling',original.detector.coupling,'decision_noise_rms_a',original.detector.sigma_a);
cfg.bits_per_frame = round(cfg.duration_per_frame_s*cfg.bit_rate);
cfg.payload_bits = cfg.bits_per_frame-cfg.pilot_bits;
cfg.sample_rate = cfg.bit_rate*cfg.samples_per_bit;
cfg.sample_noise_rms_a = cfg.decision_noise_rms_a*sqrt(cfg.samples_per_bit);
assert(cfg.payload_bits>0 && mod(cfg.pilot_bits,2)==0 && cfg.pilot_bits>0, ...
    '帧内应包含等量的 0/1 训练比特、以及数据比特。');

source = readtable(csv,'TextType','string','Encoding','UTF-8');
assert(all(ismember(source.included,[0 1])),'配对帧标志必须为 0 或 1。');
source.included = logical(source.included);
source = source(source.level==cfg.level & source.included,:);
assert(height(source)==99*numel(cfg.seeds)*numel(cfg.radii_m)*numel(cfg.methods), ...
    '6F 归档的配对帧数异常。');
ref = uwld_ook(source,cfg.tx_on_w,original.detector);
assert(max(abs(ref.rows.conditional_ber-source.conditional_ber))<1e-12,...
    '归档公式与本次使用的理想条件 BER 不一致。');

fprintf('Checking constant-gain OOK...\n');
baseline = constant_checks(cfg);
[frames,example,noiseStats] = replay(source,cfg);
[bySeed,summary,paired] = summarize(frames,cfg);
assert(abs(noiseStats.relative_rms_error)<0.005,'积分后的噪声 RMS 校验失败。');
assert(all(abs(bySeed.oracle_ber-bySeed.oracle_analytic_ber) <= ...
    6*bySeed.oracle_conditional_se+1./bySeed.payload_bits), ...
    '逐种子理想阈值 BER 与归档公式的差超过预设 6 SE。');

stamp = string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS'));
folder = fullfile(root,'结果',"OOK波形_"+stamp);
assert(~isfolder(folder),'输出目录已存在。');
mkdir(folder);
writetable(frames,fullfile(folder,'逐帧误码.csv'),'Encoding','UTF-8');
writetable(bySeed,fullfile(folder,'各波动种子统计.csv'),'Encoding','UTF-8');
writetable(summary,fullfile(folder,'双孔径BER统计.csv'),'Encoding','UTF-8');
writetable(paired,fullfile(folder,'跟踪配对差.csv'),'Encoding','UTF-8');
writetable(baseline,fullfile(folder,'恒定信道校验.csv'),'Encoding','UTF-8');
writetable(example.wave,fullfile(folder,'示例接收波形.csv'),'Encoding','UTF-8');
writetable(example.decisions,fullfile(folder,'示例判决点.csv'),'Encoding','UTF-8');
make_figures(folder,summary,example,cfg);
write_report(folder,cfg,baseline,summary,paired,noiseStats);
files = dir(folder);
names = {files(~[files.isdir]).name};
versions = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(folder,name))), ...
    names,'UniformOutput',false);
protocol = struct('status','complete','matlab_version',version,'archive_csv',csv, ...
    'archive_csv_sha256',csvHash,'archive_protocol_sha256',sha256(sourceProtocol), ...
    'script_sha256',sha256(fullfile(root,'uwld_run_ook_waveform.m')),...
    'analytic_reference_sha256',sha256(fullfile(root,'uwld_ook.m')), ...
    'config',cfg,'noise_check',noiseStats,'constant_check_sigma_limit',6, ...
    'source_frames','6F level 6, 5 wave seeds, each frame 1–99 after excluding frame 0', ...
    'optical_channel','piecewise constant within each 40 ms frame, static average scattering halo', ...
    'randomness','Common pilot/sample noise and payload bits between apertures and tracking methods, independent stream per wave seed', ...
    'receivers','ideal frame midpoint vs same-frame balanced pilot mean midpoint, known positive optical gain', ...
    'output_versions',{versions});
file = fopen(fullfile(folder,'运行协议.json'),'w','n','UTF-8');
assert(file>=0,'无法写入运行协议。');
cleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
fprintf(file,'%s\n',jsonencode(protocol,'PrettyPrint',true));
fprintf('OOK_WAVEFORM_OUTPUT=%s\n',folder);
end

function checks = constant_checks(c)
gains = [0;0.02;0.064];
blocks = 50;
payload = 10000;
pilot = repmat(logical([0 1]),1,c.pilot_bits/2);
rngSeed = 817950;
stream = RandStream('mt19937ar','Seed',rngSeed);
ideal = zeros(size(gains));
pilotCounts = zeros(blocks,numel(gains));
for j = 1:blocks
    [tx,bits,noise] = symbol_waveforms(stream,pilot,payload,c);
    for g = 1:numel(gains)
        on = c.responsivity_a_w*c.coupling*c.tx_on_w*gains(g);
        [errors,estimatedErrors] = receive(tx,noise,bits,pilot,on);
        ideal(g) = ideal(g)+errors;
        pilotCounts(j,g) = estimatedErrors;
    end
end
n = blocks*payload;
on = c.responsivity_a_w*c.coupling*c.tx_on_w*gains;
expected = q_error(on,c.decision_noise_rms_a);
pilotExpected = q_error(on,c.decision_noise_rms_a*sqrt(1+1/c.pilot_bits));
z = (ideal-n*expected)./sqrt(n*expected.*(1-expected));
assert(all(abs(z)<6),'恒定链路的理想阈值 BER 校验失败。');
estimate = sum(pilotCounts,1).';
pilotSE = std(pilotCounts/payload,0,1).'/sqrt(blocks);
assert(all(abs(estimate/n-pilotExpected)<=6*pilotSE+2/n), ...
    '恒定链路的训练阈值 BER 校验失败。');
lo = zeros(size(gains));
hi = lo;
for g = 1:numel(gains)
    [lo(g),hi(g)] = wilson(ideal(g),n);
end
checks = table(gains,repmat(n,size(gains)),expected,ideal,ideal/n,lo,hi,z, ...
    pilotExpected,estimate,estimate/n,pilotSE,repmat(rngSeed,size(gains)), ...
    'VariableNames',{'channel_gain','payload_bits','oracle_analytic_ber','oracle_errors','oracle_ber', ...
    'oracle_wilson95_lo','oracle_wilson95_hi','oracle_z','pilot_marginal_analytic_ber', ...
    'pilot_errors','pilot_ber','pilot_block_se','bit_noise_seed'});
end

function [frames,example,noiseStats] = replay(source,c)
pilot = repmat(logical([0 1]),1,c.pilot_bits/2);
count = numel(c.seeds)*numel(c.methods)*numel(c.radii_m);
parts = cell(1,count);
k = 0;
noiseN = 0;
noiseEnergy = 0;
example = [];
for seed = c.seeds
    stream = RandStream('mt19937ar','Seed',c.base_bit_noise_seed+seed);
    rows = source(source.seed==seed,:);
    groups = cell(numel(c.radii_m),numel(c.methods));
    for a = 1:numel(c.radii_m)
        for m = 1:numel(c.methods)
            take = abs(rows.radius_m-c.radii_m(a))<1e-12 & rows.method==c.methods(m);
            groups{a,m} = sortrows(rows(take,:),'frame');
            assert(isequal(groups{a,m}.frame,(1:99)') && ...
                max(abs(groups{a,m}.time_s-(1:99)'*c.duration_per_frame_s))<1e-12, ...
                '三种跟踪方式须使用完全相同的 99 帧。');
        end
    end
    oracleErrors = zeros(99,numel(groups));
    pilotErrors = zeros(size(oracleErrors));
    pilotThresholds = zeros(size(oracleErrors));
    inverted = false(size(oracleErrors));
    for f = 1:99
        [tx,bits,noise] = symbol_waveforms(stream,pilot,c.payload_bits,c);
        decisionNoise = mean(noise,1);
        noiseEnergy = noiseEnergy+sum(decisionNoise.^2);
        noiseN = noiseN+numel(decisionNoise);
        for g = 1:numel(groups)
            power = groups{g}.power_w(f);
            on = c.responsivity_a_w*c.coupling*power;
            [oracleErrors(f,g),pilotErrors(f,g),pilotThresholds(f,g),inverted(f,g),samples,measured] = ...
                receive(tx,noise,bits,pilot,on);
            if seed==c.seeds(1) && f==c.demo_frame && g==1
                example = waveform_example(tx,samples,measured,bits,pilot,on,pilotThresholds(f,g),c);
            end
        end
    end
    for g = 1:numel(groups)
        d = groups{g}(:,{'level','seed','frame','time_s','method','radius_m','power_w'});
        d.payload_bits = repmat(c.payload_bits,height(d),1);
        d.oracle_errors = oracleErrors(:,g);
        d.pilot_errors = pilotErrors(:,g);
        d.oracle_ber = d.oracle_errors./d.payload_bits;
        d.pilot_ber = d.pilot_errors./d.payload_bits;
        d.on_current_a = c.responsivity_a_w*c.coupling*d.power_w;
        d.oracle_threshold_a = d.on_current_a/2;
        d.pilot_threshold_a = pilotThresholds(:,g);
        d.pilot_inverted_levels = inverted(:,g);
        d.oracle_analytic_ber = q_error(d.on_current_a,c.decision_noise_rms_a);
        d.pilot_marginal_analytic_ber = q_error(d.on_current_a,c.decision_noise_rms_a*sqrt(1+1/c.pilot_bits));
        assert(max(abs(d.oracle_analytic_ber-groups{g}.conditional_ber))<1e-12, ...
            '帧内发射功率或响应度与现有归档不匹配。');
        k = k+1;
        parts{k} = d;
    end
    fprintf('Wave seed %d complete.\n',seed);
end
frames = sortrows(vertcat(parts{:}),{'radius_m','method','seed','frame'});
rmsA = sqrt(noiseEnergy/noiseN);
noiseStats = struct('decision_sample_count',noiseN,'decision_rms_a',rmsA, ...
    'relative_rms_error',rmsA/c.decision_noise_rms_a-1);
assert(~isempty(example),'波形示例帧不存在。');
end

function [tx,bits,noise] = symbol_waveforms(stream,pilot,payload,c)
bits = rand(stream,1,payload)<0.5;
tx = repmat(double([pilot,bits]),c.samples_per_bit,1);
noise = c.sample_noise_rms_a*randn(stream,c.samples_per_bit,size(tx,2));
end

function [oracleErrors,pilotErrors,midpoint,inverted,samples,measured] = receive(tx,noise,bits,pilot,on)
samples = on*tx+noise;
measured = mean(samples,1);
training = measured(1:numel(pilot));
offMean = mean(training(~pilot));
onMean = mean(training(pilot));
midpoint = (offMean+onMean)/2;
inverted = onMean<offMean;
payload = measured(numel(pilot)+1:end);
oracleErrors = nnz((payload>=on/2)~=bits);
pilotErrors = nnz((payload>=midpoint)~=bits);
end

function e = waveform_example(tx,samples,measured,bits,pilot,on,midpoint,c)
nPilot = numel(pilot);
range = nPilot-7:nPilot+16;
bitSlot = repelem(range,c.samples_per_bit).';
sampleTime = (((range(1)-1)*c.samples_per_bit:(range(end)*c.samples_per_bit-1))'+0.5)/c.sample_rate;
berRef = double([pilot,bits]);
e.wave = table(sampleTime,bitSlot,bitSlot<=nPilot,reshape(tx(:,range),[],1)*c.tx_on_w, ...
    reshape(samples(:,range),[],1), ...
    'VariableNames',{'time_s','symbol_index1','is_pilot','tx_power_w','rx_current_sample_a'});
samplesAt = measured(range).';
bitsAt = berRef(range).';
e.decisions = table(range.',(range.'-0.5)/c.bit_rate,range.'<=nPilot, ...
    bitsAt,samplesAt,repmat(on/2,numel(range),1),repmat(midpoint,numel(range),1), ...
    samplesAt>=on/2,samplesAt>=midpoint, ...
    'VariableNames',{'symbol_index1','time_s','is_pilot','tx_bit','decision_current_a', ...
    'oracle_threshold_a','pilot_threshold_a','oracle_bit','pilot_bit'});
end

function [bySeed,summary,paired] = summarize(data,c)
[id,bySeed] = findgroups(data(:,{'level','seed','radius_m','method'}));
bySeed.n_frames = splitapply(@numel,data.frame,id);
bySeed.mean_power_w = splitapply(@mean,data.power_w,id);
bySeed.payload_bits = splitapply(@sum,data.payload_bits,id);
bySeed.oracle_errors = splitapply(@sum,data.oracle_errors,id);
bySeed.pilot_errors = splitapply(@sum,data.pilot_errors,id);
bySeed.oracle_analytic_ber = splitapply(@mean,data.oracle_analytic_ber,id);
bySeed.pilot_marginal_analytic_ber = splitapply(@mean,data.pilot_marginal_analytic_ber,id);
variance = splitapply(@sum,data.payload_bits.*data.oracle_analytic_ber.*(1-data.oracle_analytic_ber),id);
bySeed.oracle_conditional_se = sqrt(variance)./bySeed.payload_bits;
bySeed.pilot_inverted_frames = splitapply(@sum,data.pilot_inverted_levels,id);
bySeed.oracle_ber = bySeed.oracle_errors./bySeed.payload_bits;
bySeed.pilot_ber = bySeed.pilot_errors./bySeed.payload_bits;
results = cell(numel(c.radii_m),numel(c.methods));
effects = cell(numel(c.radii_m),numel(c.methods)-1);
for a = 1:numel(c.radii_m)
    group = bySeed(abs(bySeed.radius_m-c.radii_m(a))<1e-12,:);
    fixed = sortrows(group(group.method=="fixed",:),'seed');
    for m = 1:numel(c.methods)
        v = sortrows(group(group.method==c.methods(m),:),'seed');
        assert(isequal(v.seed,c.seeds(:)) && all(v.payload_bits==fixed.payload_bits), ...
            '种子或有效比特数不匹配。');
        [oi,ol,oh] = mean_ci(v.oracle_ber);
        [pi,pl,ph] = mean_ci(v.pilot_ber);
        results{a,m} = table(c.radii_m(a),c.methods(m),height(v),sum(v.payload_bits), ...
            sum(v.oracle_errors),sum(v.pilot_errors),mean(v.mean_power_w),oi,ol,oh,pi,pl,ph, ...
            mean(v.oracle_analytic_ber),sum(v.pilot_inverted_frames), ...
            'VariableNames',{'radius_m','method','wave_seed_count','payload_bits','oracle_errors','pilot_errors', ...
            'mean_power_w','oracle_ber','oracle_ci95_lo','oracle_ci95_hi','pilot_ber','pilot_ci95_lo', ...
            'pilot_ci95_hi','oracle_analytic_ber','pilot_inverted_frames'});
        if m>1
            [dm,dl,dh] = mean_ci(v.oracle_ber-fixed.oracle_ber);
            [dp,dpl,dph] = mean_ci(v.pilot_ber-fixed.pilot_ber);
            effects{a,m-1} = table(c.radii_m(a),c.methods(m),dm,dl,dh,dp,dpl,dph, ...
                'VariableNames',{'radius_m','method_minus_fixed','oracle_delta_ber','oracle_ci95_lo', ...
                'oracle_ci95_hi','pilot_delta_ber','pilot_ci95_lo','pilot_ci95_hi'});
        end
    end
end
summary = sortrows(vertcat(results{:}),'radius_m');
paired = sortrows(vertcat(effects{:}),'radius_m');
end

function p = q_error(on,sigma)
p = 0.5*erfc(on/(2*sqrt(2)*sigma));
end

function [mu,lo,hi] = mean_ci(v)
assert(numel(v)==5,'95%%区间使用五个独立波动种子。');
mu = mean(v);
d = 2.7764451051978*std(v,0)/sqrt(numel(v));
lo = mu-d;
hi = mu+d;
end

function [lo,hi] = wilson(errors,n)
z = 1.95996398454005;
p = errors/n;
center = (p+z^2/(2*n))/(1+z^2/n);
d = z*sqrt(p*(1-p)/n+z^2/(4*n^2))/(1+z^2/n);
lo = max(0,center-d);
hi = min(1,center+d);
end

function make_figures(folder,summary,example,c)
fig = figure('Visible','off','Color','white','Position',[60 60 1130 540]);
cleanup = onCleanup(@() close(fig)); %#ok<NASGU>
layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
names = {'固定孔径','理想居中','延迟一帧'};
colors = [0.15 0.38 0.65;0.79 0.38 0.16];
for a = 1:numel(c.radii_m)
    ax = nexttile(layout);
    group = summary(summary.radius_m==c.radii_m(a),:);
    [valid,i] = ismember(c.methods,group.method);
    assert(all(valid),'图表分组不完整。');
    group = group(i,:);
    x = (1:numel(names))';
    hold(ax,'on');
    errorbar(ax,x-.08,group.oracle_ber,group.oracle_ber-group.oracle_ci95_lo, ...
        group.oracle_ci95_hi-group.oracle_ber,'o','LineWidth',1.6,'Color',colors(1,:), ...
        'MarkerFaceColor',colors(1,:),'DisplayName','已知信道阈值');
    errorbar(ax,x+.08,group.pilot_ber,group.pilot_ber-group.pilot_ci95_lo, ...
        group.pilot_ci95_hi-group.pilot_ber,'s','LineWidth',1.6,'Color',colors(2,:), ...
        'MarkerFaceColor',colors(2,:),'DisplayName','训练比特阈值');
    ax.FontName='Microsoft YaHei';
    xlim(ax,[.65 3.35]);
    xticks(ax,x);
    xticklabels(ax,names);
    ylabel(ax,'误码率');
    title(ax,sprintf('接收半径 %g mm',c.radii_m(a)*1e3));
    grid(ax,'on');
    if a==1, legend(ax,'Location','best'); end
end
title(layout,'5 m 未编码 OOK · 五个波动种子的均值与近似 95% 区间','FontName','Microsoft YaHei');
exportgraphics(fig,fullfile(folder,'双孔径BER对照.png'),'Resolution',165);

clf(fig);
fig.Position(4)=650;
layout = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
wave = example.wave;
decisions = example.decisions;
ax = nexttile(layout);
stairs(ax,wave.time_s*1e6,wave.tx_power_w*1e3,'LineWidth',1.65,'Color',colors(1,:));
xline(ax,c.pilot_bits/c.bit_rate*1e6,':','数据开始','FontName','Microsoft YaHei');
ylabel(ax,'发射功率 (mW)');
ax.FontName='Microsoft YaHei';
grid(ax,'on');
ylim(ax,[-.1 1.3]*c.tx_on_w*1e3);
ax = nexttile(layout);
plot(ax,wave.time_s*1e6,wave.rx_current_sample_a*1e6,'Color',[.49 .55 .62], ...
    'DisplayName','接收电流采样');
hold(ax,'on');
plot(ax,decisions.time_s*1e6,decisions.decision_current_a*1e6,'o', ...
    'Color',colors(1,:),'LineWidth',1.3,'MarkerFaceColor',colors(1,:), ...
    'DisplayName','每比特积分判决');
yline(ax,decisions.oracle_threshold_a(1)*1e6,'--','Color',colors(1,:),'DisplayName','已知信道阈值');
yline(ax,decisions.pilot_threshold_a(1)*1e6,'-.','Color',colors(2,:),'DisplayName','训练比特阈值');
xline(ax,c.pilot_bits/c.bit_rate*1e6,':','HandleVisibility','off');
ax.FontName='Microsoft YaHei';
grid(ax,'on');
xlabel(ax,'帧内时间 (µs)');
ylabel(ax,'接收电流 (µA)');
legend(ax,'Location','best');
linkaxes(findall(fig,'Type','axes'),'x');
xlim(ax,[min(wave.time_s) max(wave.time_s)]*1e6);
title(layout,sprintf('NRZ-OOK 示例 · 种子 %d · 第 %d 帧 · 0.55 mm 固定孔径', ...
    c.seeds(1),c.demo_frame),'FontName','Microsoft YaHei');
exportgraphics(fig,fullfile(folder,'OOK收发波形.png'),'Resolution',165);
end

function write_report(folder,c,baseline,s,paired,noiseStats)
file = fopen(fullfile(folder,'波形级OOK报告.md'),'w','n','UTF-8');
assert(file>=0,'无法写入中文报告。');
cleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
fprintf(file,['# 5 m 水下光链路波形级 OOK\n\n' ...
    '本轮使用 6F 的 5 m、532 nm、6 级子谐波归档。固定、理想居中和延迟一帧三种跟踪共用相同波动实现、' ...
    '静态散射背景、发射比特和电流噪声样本。每个种子使用从第二帧起的 99 帧，双孔径各自计算。\n\n' ...
    '## 发射、接收和恒定信道检查\n\n' ...
    '使用未编码 NRZ-OOK，发射 0 和 1 的功率分别为 0 W 和 %.3g mW，示例速率 %.3g Mb/s。' ...
    '每个 40 ms 信道帧含 %d 个比特，前 %d 个交替 0/1 用于训练，剩余 %d 个由等概随机比特组成。' ...
    '两种判决都只在数据比特上计误码。每个比特按 %d 个点采样并做均值积分。' ...
    '接收响应度 %.2f A/W、耦合效率 %.2f，判决点高斯电流噪声 RMS %.3g µA。' ...
    '原始采样噪声 RMS 为判决点 RMS 乘以采样点数平方根，积分后实测 %.6g µA。\n\n' ...
    '已知信道时，阈值为本帧 1 电平电流的一半。训练阈值取本帧已知 0/1 样本均值的中点。' ...
    '两者使用同一批数据和噪声。噪声独立于发射比特，接收机明确知道符号定时及训练比特位置。\n\n' ...
    '| 恒定增益 | 数据比特数 | 理论 BER | 判错数 | 已知信道 BER | 训练阈值 BER |\n' ...
    '| --- | ---: | ---: | ---: | ---: | ---: |\n'], ...
    c.tx_on_w*1e3,c.bit_rate/1e6,c.bits_per_frame,c.pilot_bits,c.payload_bits,c.samples_per_bit, ...
    c.responsivity_a_w,c.coupling,c.decision_noise_rms_a*1e6,noiseStats.decision_rms_a*1e6);
for i = 1:height(baseline)
    b = baseline(i,:);
    fprintf(file,'| %.3g | %d | %.7g | %d | %.7g | %.7g |\n', ...
        b.channel_gain,b.payload_bits,b.oracle_analytic_ber,b.oracle_errors,b.oracle_ber,b.pilot_ber);
end
fprintf(file,['\n固定增益理想阈值按等概 OOK 检查，理论 BER = Q(I₁/2σ)。' ...
  '训练阈值的方差可用 σ²/N_pilot 表示，边际 BER 的解析参考在 CSV 中。' ...
  '同一帧的数据比特共用一个训练阈值，逐帧统计时保留这种相关性。\n\n' ...
  '## 5 m 波形级误码结果\n\n' ...
  '| 半径 (mm) | 跟踪方式 | 数据比特数 | 已知阈值误码数 | 已知阈值 BER | 训练阈值误码数 | 训练阈值 BER |\n' ...
  '| ---: | --- | ---: | ---: | ---: | ---: | ---: |\n']);
labels = ["固定孔径","理想居中","延迟一帧"];
for i = 1:height(s)
    t = s(i,:);
    name = labels(c.methods==t.method);
    fprintf(file,'| %.3g | %s | %d | %d | %.7g | %d | %.7g |\n', ...
        1e3*t.radius_m,name,t.payload_bits,t.oracle_errors,t.oracle_ber,t.pilot_errors,t.pilot_ber);
end
fprintf(file,['\n配对区间用五个波动种子的序列均值计算，条件于现有散射背景和示例探测器。' ...
  '下列差值为延迟一帧减固定孔径，负值表示跟踪后误码率下降。\n\n']);
for a = 1:numel(c.radii_m)
    t = paired(paired.radius_m==c.radii_m(a) & paired.method_minus_fixed=="delayed",:);
    fprintf(file,'- %.3g mm 的训练阈值 BER 差为 %.6g，近似 95%% 区间 [%.6g, %.6g]。\n', ...
        1e3*t.radius_m,t.pilot_delta_ber,t.pilot_ci95_lo,t.pilot_ci95_hi);
end
fprintf(file,['\n本轮采用帧内平坦衰落、理想矩形脉冲和积分判决。1 Mb/s 设定每帧的抽样比特数。' ...
  '实际链路的码率上限、码间干扰和 BER 需要在引入时延分布、接收机带宽和实际噪声标定后评估。\n\n' ...
  '- [双孔径 BER 对照](双孔径BER对照.png)\n' ...
  '- [收发电流波形](OOK收发波形.png)\n' ...
  '- [误码统计表](双孔径BER统计.csv)\n' ...
  '- [五种子配对差](跟踪配对差.csv)\n' ...
  '- [逐帧误码记录](逐帧误码.csv)\n' ...
  '- [运行协议和 SHA256](运行协议.json)\n']);
end

function hex = sha256(file)
stream = fopen(file,'rb');
assert(stream>=0,'无法读取文件 %s。',file);
cleanup = onCleanup(@() fclose(stream)); %#ok<NASGU>
digest = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(stream)
    bytes = fread(stream,2^20,'*int8');
    if ~isempty(bytes), digest.update(bytes); end
end
hex = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

