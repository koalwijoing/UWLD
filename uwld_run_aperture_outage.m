function folder = uwld_run_aperture_outage()
% 同一 5 m 归档的孔径扫描、低功率事件统计与等均值 BER 对照。
root = fileparts(mfilename('fullpath'));
archive = "E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j";
previous = fullfile(root,'结果','跟踪延迟_20261124_191848_556');
previousCsv = fullfile(previous,'逐帧延迟回放.csv');
p = jsondecode(fileread(fullfile(previous,'运行协议.json'),Encoding="UTF-8"));
entry = p.output_versions(strcmp({p.output_versions.file},'逐帧延迟回放.csv'));
previousHash = sha256(previousCsv);
assert(strcmp(p.status,'complete') && isscalar(entry) && strcmp(entry.sha256,previousHash), ...
    '既有延迟回放未通过指纹检查。');
c = struct('level',6,'wave_seeds',638000:638004,'radii_m',[.55 1.5 2.5 3 5]*1e-3, ...
    'methods',["fixed","ideal","delayed"],'labels',["固定","理想居中","40 ms 跟踪"], ...
    'sample_s',.04,'first_frame0',3,'dose',"medium",'detector',p.config.detector, ...
    'tx_on_w',.001,'ber_targets',[.1 .01 1e-3 1e-4],'matched_mean_w',[20 40 60]*1e-6, ...
    'guide_noise_seed',650671);
kk = c.detector.responsivity_a_w*c.detector.coupling/(2*sqrt(2)*c.detector.sigma_a);
c.ber_thresholds_w = erfcinv(2*c.ber_targets)/kk;
c.thresholds_w = unique([(0:.5:80)*1e-6,c.ber_thresholds_w]);
assert(isequal(c.detector,struct('responsivity_a_w',.3,'coupling',.8,'sigma_a',2e-6)), ...
    '当前报告使用既有 0.30 A/W、0.80 和 2 µA 等效判决噪声。');
assert(validate_runs(),'连续低功率事件合成验证失败。');

fprintf('Importing 6F archive...\n');
runs = uwld_import_python(archive);
r = runs{3};
clear runs
assert(r.parameters.subharmonic_levels==c.level && r.parameters.distance_m==5 && ...
    r.parameters.input_w==c.tx_on_w && isequal(r.wave_seeds(:),c.wave_seeds(:)) && ...
    numel(r.time_s)==100 && max(abs(diff(r.time_s)-c.sample_s))<1e-12 && ...
    all(ismember(r.aperture_radii_m,c.radii_m)), '6F 归档与孔径扫描协议不一致。');
knownRadii = r.aperture_radii_m;
sourceHashes = r.imported_python;
blocks = cell(size(c.wave_seeds));
for j = 1:numel(c.wave_seeds)
    run = uwld_tracking(r,j,c.dose,1,c.radii_m);
    blocks{j} = run.rows;
    fprintf('Aperture scan seed %d complete.\n',c.wave_seeds(j));
end
clear runs r run
rows = vertcat(blocks{:});
assert(all(rows.included | rows.frame<c.first_frame0),'某一孔径出窗或有缺帧，配对需重新核查。');
rows.included = rows.included & rows.frame>=c.first_frame0;
rows = sortrows(rows,{'seed','method','radius_m','frame'});
[checks,rows] = reconcile(rows,previousCsv,knownRadii,c);
ook = uwld_ook(rows,c.tx_on_w,c.detector);
rows = ook.rows;
[facts,thresholds,events,matched] = evaluate(rows,c,kk);
[summary,outage,paired,matchedSummary] = summarize(facts,thresholds,matched,c);
assert(all(matched.fading_ber_penalty>=-1e-13),'等均值条件 BER 与常功率比较失败。');

stamp = string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS'));
folder = fullfile(root,'结果',"孔径与中断_"+stamp);
assert(~isfolder(folder),'输出目录已存在。');
mkdir(folder);
writetable(rows,fullfile(folder,'逐帧孔径功率与BER.csv'),'Encoding','UTF-8');
writetable(facts,fullfile(folder,'各波动种子孔径统计.csv'),'Encoding','UTF-8');
writetable(summary,fullfile(folder,'孔径扫描汇总.csv'),'Encoding','UTF-8');
writetable(thresholds,fullfile(folder,'门限扫描逐种子.csv'),'Encoding','UTF-8');
writetable(outage,fullfile(folder,'门限扫描汇总.csv'),'Encoding','UTF-8');
writetable(paired,fullfile(folder,'门限占比配对差.csv'),'Encoding','UTF-8');
writetable(events,fullfile(folder,'示例BER门限连续低功率事件.csv'),'Encoding','UTF-8');
writetable(matched,fullfile(folder,'等均值BER逐种子.csv'),'Encoding','UTF-8');
writetable(matchedSummary,fullfile(folder,'等均值BER汇总.csv'),'Encoding','UTF-8');
render(folder,summary,outage,matchedSummary,c);
write_report(folder,summary,outage,paired,matchedSummary,c,checks);

files = dir(folder);
names = {files(~[files.isdir]).name};
versions = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(folder,name))), ...
    names,'UniformOutput',false);
files = {'uwld_run_aperture_outage.m','uwld_tracking.m','uwld_import_python.m','uwld_ook.m','uwld_localize.m'};
sourceVersions = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(root,name))),...
    files,'UniformOutput',false);
protocol = struct('status','complete','matlab_version',version,'config',c,'archive_hashes',sourceHashes, ...
    'previous_delay_csv',previousCsv,'previous_delay_csv_sha256',previousHash,'input_checks',checks, ...
    'outage_definition','Frame power strictly below the threshold, zero-order hold for 0.04 s. No runs across sequence boundaries.', ...
    'boundary_runs','Observed duration only. Mark left and right censored when touching sequence boundaries.', ...
    'matched_mean_definition','In a separate hypothetical comparison, P(t)/mean(P) times a shared reference power.', ...
    'source_versions',{sourceVersions},'output_versions',{versions});
fid = fopen(fullfile(folder,'运行协议.json'),'w','n','UTF-8');
assert(fid>=0,'无法写入运行协议。');
closer = onCleanup(@() fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(protocol,'PrettyPrint',true));
fprintf('APERTURE_OUTAGE_OUTPUT=%s\n',folder);
end

function [checks,rows] = reconcile(rows,previous,known,c)
base = readtable(previous,'Encoding','UTF-8','TextType','string');
key = {'radius_m','method','seed','frame'};
left = sortrows(rows(ismember(rows.radius_m,known),:),key);
right = sortrows(base(ismember(base.method,c.methods),:),key);
assert(isequal(left(:,key),right(:,key)) && isequal(left.included,logical(right.included)), ...
    '已归档的双孔径比较没有使用同一帧掩码。');
delta = max(abs(left.power_w-right.power_w));
assert(delta<=1e-15,'扫描结果与既有双孔径积分不一致。');
novel = rows.method=="fixed" & ~ismember(rows.radius_m,known);
assert(all(isnan(rows.archived_fixed_w(novel))), '新孔径不应附有旧档孔径功率。');
minIncrement = 0;
for seed = c.wave_seeds
    for method = c.methods
        keep = rows.seed==seed & rows.method==method & rows.included;
        q = sortrows(rows(keep,:),{'radius_m','frame'});
        assert(height(q)==97*numel(c.radii_m), '有效帧数不一致。');
        u = reshape(q.power_w,97,[]);
        minIncrement = min(minIncrement,min(diff(u,1,2),[],'all'));
    end
end
assert(minIncrement>=-1e-14,'对齐条件相同的同心孔径功率违背单调性。');
checks = struct('previous_rows_matched',height(left),'max_previous_power_difference_w',delta, ...
    'min_negative_aperture_increment_w',minIncrement,'retained_rows',nnz(rows.included), ...
    'frames_per_seed_and_method',97,'prototype_run_duration_check',true);
end

function pass = validate_runs()
[s,e,l,r] = runs_in_window(logical([1 1 0 1 0 0 1 1]'));
pass = isequal(s,[1;4;7]) && isequal(e,[2;4;8]) && ...
    isequal(l,[true;false;false]) && isequal(r,[false;false;true]);
[s,e,l,r] = runs_in_window(true(5,1));
pass = pass && isequal(s,1) && isequal(e,5) && l && r && ...
    isempty(runs_in_window(false(5,1)));
end

function [first,last,startBoundary,endBoundary] = runs_in_window(flag)
edges = diff([0; double(flag(:)); 0]);
first = find(edges==1);
last = find(edges==-1)-1;
startBoundary = first==1;
endBoundary = last==numel(flag);
end

function [facts,thresholds,events,matched] = evaluate(rows,c,kk)
[group,ids] = findgroups(rows(:,{'seed','radius_m','method'}));
n = height(ids);
part = cell(n,1);
outs = cell(n,1);
eventBlocks = cell(n,numel(c.ber_targets));
matchBlocks = cell(n,1);
qref = .5*erfc(c.matched_mean_w*kk);
for j = 1:n
    t = sortrows(rows(group==j & rows.included,:),'frame');
    assert(isequal(t.frame,(c.first_frame0:99).'), '低功率事件要求连续有效帧。');
    power = t.power_w;
    avg = mean(power);
    sp = sort(power);
    part{j} = table(ids.seed(j),ids.radius_m(j),ids.method(j),numel(power),avg, ...
        sp(ceil(.05*numel(sp))),var(power,1)/avg^2,mean(t.conditional_ber), ...
        'VariableNames',{'seed','radius_m','method','frame_count','mean_power_w', ...
        'power_p05_w','scintillation','mean_ber'});
    idealized = (power/avg).*c.matched_mean_w;
    assert(max(abs(mean(idealized,1)-c.matched_mean_w))<1e-17, '等均值对照输入出错。');
    ber = mean(.5*erfc(idealized*kk),1);
    kMean = numel(c.matched_mean_w);
    matchBlocks{j} = table(repmat(ids.seed(j),kMean,1),repmat(ids.radius_m(j),kMean,1), ...
        repmat(ids.method(j),kMean,1),c.matched_mean_w.',ber.',qref.',(ber-qref).', ...
        'VariableNames',{'seed','radius_m','method','reference_mean_w','matched_ber', ...
        'constant_power_ber','fading_ber_penalty'});
    nt = numel(c.thresholds_w);
    v = repmat(ids(j,:),nt,1);
    v.power_threshold_w = c.thresholds_w.';
    v.target_conditional_ber = NaN(nt,1);
    [chosen,target] = ismember(v.power_threshold_w,c.ber_thresholds_w);
    v.target_conditional_ber(chosen) = c.ber_targets(target(chosen));
    v.frames_below = zeros(nt,1);
    v.fraction_below = zeros(nt,1);
    v.observed_time_below_s = zeros(nt,1);
    v.observed_runs = zeros(nt,1);
    v.boundary_runs = zeros(nt,1);
    v.longest_observed_run_s = zeros(nt,1);
    v.longest_observed_touches_edge = false(nt,1);
    v.complete_run_mean_duration_s = NaN(nt,1);
    for h = 1:nt
        low = power<c.thresholds_w(h);
        [first,last,left,right] = runs_in_window(low);
        durations = (last-first+1)*c.sample_s;
        censored = left|right;
        v.frames_below(h) = nnz(low);
        v.fraction_below(h) = nnz(low)/numel(low);
        v.observed_time_below_s(h) = nnz(low)*c.sample_s;
        v.observed_runs(h) = numel(first);
        v.boundary_runs(h) = nnz(censored);
        if ~isempty(durations)
            v.longest_observed_run_s(h) = max(durations);
            v.longest_observed_touches_edge(h) = any(censored & durations==max(durations));
            v.complete_run_mean_duration_s(h) = mean(durations(~censored));
        end
        assert(abs(sum(durations)-v.observed_time_below_s(h))<1e-12,'低功率事件时长账本不一致。');
        if chosen(h)
            eventsAtGate = repmat(ids(j,:),numel(first),1);
            eventsAtGate.power_threshold_w = repmat(c.thresholds_w(h),numel(first),1);
            eventsAtGate.target_conditional_ber = repmat(c.ber_targets(target(h)),numel(first),1);
            eventsAtGate.first_frame0 = t.frame(first);
            eventsAtGate.last_frame0 = t.frame(last);
            eventsAtGate.first_time_s = t.time_s(first);
            eventsAtGate.end_time_exclusive_s = t.time_s(last)+c.sample_s;
            eventsAtGate.observed_duration_s = durations;
            eventsAtGate.left_boundary = left;
            eventsAtGate.right_boundary = right;
            eventBlocks{j,target(h)} = eventsAtGate;
        end
    end
    assert(all(diff(v.fraction_below)>=0),'功率门限曲线应为非递减。');
    outs{j} = v;
end
facts = vertcat(part{:});
facts.si_ratio_to_055mm = nan(height(facts),1);
for j = 1:height(facts)
    row = facts(j,:);
    base = facts(facts.seed==row.seed & facts.method==row.method & facts.radius_m==min(c.radii_m),:);
    assert(height(base)==1 && base.scintillation>0,'最小孔径的闪烁参考无效。');
    facts.si_ratio_to_055mm(j) = row.scintillation/base.scintillation;
end
thresholds = vertcat(outs{:});
events = vertcat(eventBlocks{:});
matched = vertcat(matchBlocks{:});
end

function [summary,outage,paired,ms] = summarize(facts,thresholds,matched,c)
[id,summary] = findgroups(facts(:,{'radius_m','method'}));
summary.wave_seed_count = splitapply(@numel,facts.seed,id);
summary.mean_power_w = splitapply(@mean,facts.mean_power_w,id);
summary.mean_p05_w = splitapply(@mean,facts.power_p05_w,id);
summary.mean_scintillation = splitapply(@mean,facts.scintillation,id);
summary.mean_si_ratio_to_055mm = splitapply(@mean,facts.si_ratio_to_055mm,id);
summary.mean_ber = splitapply(@mean,facts.mean_ber,id);

[id,outage] = findgroups(thresholds(:,{'radius_m','method','power_threshold_w'}));
outage.target_conditional_ber = splitapply(@(x)x(1),thresholds.target_conditional_ber,id);
outage.seed_count = splitapply(@numel,thresholds.seed,id);
outage.mean_fraction_below = splitapply(@mean,thresholds.fraction_below,id);
outage.min_seed_fraction = splitapply(@min,thresholds.fraction_below,id);
outage.max_seed_fraction = splitapply(@max,thresholds.fraction_below,id);
outage.total_frames_below = splitapply(@sum,thresholds.frames_below,id);
outage.total_observed_runs = splitapply(@sum,thresholds.observed_runs,id);
outage.total_boundary_runs = splitapply(@sum,thresholds.boundary_runs,id);
outage.longest_observed_run_s = splitapply(@max,thresholds.longest_observed_run_s,id);
outage.longest_run_touches_boundary = splitapply(@(d,e)any(e(d==max(d))), ...
    thresholds.longest_observed_run_s,thresholds.longest_observed_touches_edge,id);

[id,ms] = findgroups(matched(:,{'radius_m','method','reference_mean_w'}));
ms.mean_matched_ber = splitapply(@mean,matched.matched_ber,id);
ms.constant_power_ber = splitapply(@(x)x(1),matched.constant_power_ber,id);
ms.mean_fading_ber_penalty = splitapply(@mean,matched.fading_ber_penalty,id);
ms.fading_ci95_half = 2.7764451051978*splitapply(@std,matched.fading_ber_penalty,id)/sqrt(numel(c.wave_seeds));

rows = cell(numel(c.radii_m),numel(c.thresholds_w),2);
for a = 1:numel(c.radii_m)
    for h = 1:numel(c.thresholds_w)
        block = thresholds(thresholds.radius_m==c.radii_m(a) & ...
            thresholds.power_threshold_w==c.thresholds_w(h),:);
        fixed = sortrows(block(block.method=="fixed",:),'seed');
        for m = 2:numel(c.methods)
            current = sortrows(block(block.method==c.methods(m),:),'seed');
            assert(isequal(fixed.seed,current.seed) && isequal(fixed.seed,c.wave_seeds(:)), ...
                '门限对照要求五个相同的波动种子。');
            d = current.fraction_below-fixed.fraction_below;
            rows{a,h,m-1} = table(c.radii_m(a),c.thresholds_w(h),fixed.target_conditional_ber(1), ...
                c.methods(m),mean(d),2.7764451051978*std(d)/sqrt(numel(d)), ...
                'VariableNames',{'radius_m','power_threshold_w','target_conditional_ber','method_minus_fixed', ...
                'mean_outage_fraction_change','paired_ci95_half'});
        end
    end
end
paired = vertcat(rows{:});
for b = 1:numel(c.methods)
    method = c.methods(b);
    taken = outage(outage.method==method,:);
    taken = sortrows(taken,{'radius_m','power_threshold_w'});
    u = reshape(taken.mean_fraction_below,numel(c.thresholds_w),[]);
    assert(all(diff(u,1,2)<=1e-12,'all'),'相同指令下，扩孔径不能增大门限低功率占比。');
end
end

function render(folder,s,o,ms,c)
fig = figure('Visible','off','Color','white','Position',[40 40 1130 690]);
closer = onCleanup(@() close(fig)); %#ok<NASGU>
colors = [.16 .39 .66;.17 .52 .37;.80 .36 .16];
font = 'Microsoft YaHei';
layout = tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
gate = c.ber_thresholds_w(c.ber_targets==1e-4);
ref = 40e-6;
for k = 1:4
    ax = nexttile(layout);
    hold(ax,'on');
    set(ax,'FontName',font);
    for b = 1:numel(c.methods)
        method = c.methods(b);
        base = s(s.method==method,:);
        if k==1
            val = base.mean_power_w*1e6;
        elseif k==2
            val = base.mean_scintillation;
            ax.YScale = 'log';
        elseif k==3
            val = o.mean_fraction_below(o.method==method & o.power_threshold_w==gate)*100;
        else
            val = ms.mean_fading_ber_penalty(ms.method==method & abs(ms.reference_mean_w-ref)<1e-18);
            ax.YScale = 'log';
        end
        plot(ax,base.radius_m*1e3,val,'o-','Color',colors(b,:),'MarkerFaceColor',colors(b,:), ...
            'LineWidth',1.55,'DisplayName',c.labels(b));
    end
    labels = ["接收功率（µW）","归一化功率方差","低于示例门限的帧占比（%）","功率起伏造成的 BER 增量"];
    headings = ["平均接收功率","孔径与功率闪烁", ...
        "BER = 10^{-4} 对应的示例功率门限","等平均接收功率 40 µW"];
    ylabel(ax,labels(k));
    title(ax,headings(k));
    xlabel(ax,'接收半径（mm）');
    xticks(ax,c.radii_m*1e3);
    ax.YMinorGrid='off';
    grid(ax,'on');
    if k==1, legend(ax,'Location','best','FontName',font); end
end
title(layout,'5 m · 相同光斑的接收孔径扫描','FontName',font);
exportgraphics(fig,fullfile(folder,'孔径扫描与等功率BER.png'),'Resolution',165);

clf(fig);
layout = tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
rset = [.55 1.5 3]*1e-3;
for a = 1:numel(rset)
    ax = nexttile(layout);
    hold(ax,'on');
    for b = 1:numel(c.methods)
        t = sortrows(o(abs(o.radius_m-rset(a))<1e-12 & o.method==c.methods(b),:),'power_threshold_w');
        plot(ax,t.power_threshold_w*1e6,t.mean_fraction_below*100,'Color',colors(b,:), ...
            'LineWidth',1.5,'DisplayName',c.labels(b));
    end
    xline(ax,gate*1e6,':','HandleVisibility','off');
    ax.FontName=font;
    xlabel(ax,'接收功率门限（µW）');
    ylabel(ax,'低于门限的帧占比（%）');
    title(ax,sprintf('接收半径 %.2g mm',rset(a)*1e3));
    ylim(ax,[0 104]);
    grid(ax,'on');
    if a==1, legend(ax,'Location','best','FontName',font); end
end
ax = nexttile(layout);
hold(ax,'on');
for b = 1:numel(c.methods)
    t = sortrows(o(o.method==c.methods(b) & o.power_threshold_w==gate,:),'radius_m');
    positions = t.radius_m*1e3+.075*(b-2);
    plot(ax,positions,t.longest_observed_run_s,'o','Color',colors(b,:),'MarkerFaceColor',colors(b,:), ...
        'MarkerSize',5,'DisplayName',c.labels(b));
    hit = t.longest_run_touches_boundary;
    plot(ax,positions(hit),t.longest_observed_run_s(hit),'o','Color',colors(b,:),'MarkerSize',9, ...
        'MarkerFaceColor','white','LineWidth',1.35,'HandleVisibility','off');
end
ax.FontName=font;
xlabel(ax,'接收半径（mm）');
ylabel(ax,'最长连续低功率（s）');
title(ax,'示例 BER 门限 10^{-4} · 空心点触及序列边界');
ylim(ax,[-.08 4.15]);
xticks(ax,c.radii_m*1e3);
grid(ax,'on');
title(layout,'功率门限与观测到的连续低功率时段','FontName',font);
exportgraphics(fig,fullfile(folder,'功率门限与连续低功率.png'),'Resolution',165);
end

function write_report(folder,s,o,change,matched,c,check)
id = fopen(fullfile(folder,'孔径与中断验证报告.md'),'w','n','UTF-8');
assert(id>=0,'无法写入中文结果报告。');
closer=onCleanup(@() fclose(id)); %#ok<NASGU>
fprintf(id,['# 5 m 接收孔径、闪烁与低功率时段\n\n' ...
    '使用 6F 的 532 nm、6 级子谐波和五个波动种子。相机信号为中档，静态散射背景共用。' ...
    '每种孔径比较固定、理想居中和上一帧带噪质心跟踪。各方案共同使用 97 帧，单序列观察窗 3.88 s。' ...
    '同一跟踪方式下扩孔径的功率单调性已核对。0.55、3 mm 功率与历史回放最大差 %.6g W。\n\n' ...
    '## 孔径扫描\n\n' ...
    '归一化功率方差定义为 Var(P)/E[P]²。表中以每个种子、同一方法下的 0.55 mm 孔径作为相对参考，' ...
    '用于比较模拟孔径间的闪烁变化。接收功率、条件 BER 和闪烁分别按五个波动种子汇总。\n\n' ...
    '| 半径 (mm) | 固定功率 (µW) | 40 ms 功率 (µW) | 固定闪烁 | 40 ms 闪烁 | 固定 BER | 40 ms BER |\n' ...
    '| ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'],check.max_previous_power_difference_w);
for a = 1:numel(c.radii_m)
    f = s(s.radius_m==c.radii_m(a) & s.method=="fixed",:);
    d = s(s.radius_m==c.radii_m(a) & s.method=="delayed",:);
    fprintf(id,'| %.3g | %.6f | %.6f | %.6g | %.6g | %.6g | %.6g |\n',c.radii_m(a)*1e3, ...
        f.mean_power_w*1e6,d.mean_power_w*1e6,f.mean_scintillation,d.mean_scintillation,f.mean_ber,d.mean_ber);
end
fprintf(id,['\n## 门限和连续低功率\n\n' ...
    '低功率占比定义为 P(t) 严格低于接收门限的帧数比例。对应的门限采用既有 OOK 模型，' ...
    '响应度 0.30 A/W、耦合效率 0.80、等效判决噪声 RMS 2 µA，逐帧已知增益的中点判决。' ...
    '四个 BER 门限是研究用示例。连续帧按每帧 40 ms 计时，跨到观察边界的时段标记为截尾，' ...
    '其观测长度是持续时间的下界。零命中表示在本批序列中未观测到低功率事件。' ...
    '同一序列的时间样本相关，配对差以五个波动种子的比例求 95%% t 区间。\n\n' ...
    '| 示例 BER | 对应功率 (µW) | 接收半径 (mm) | 固定低功率占比 | 40 ms 低功率占比 | 最长观测时段固定 / 40 ms (s) |\n' ...
    '| ---: | ---: | ---: | ---: | ---: | ---: |\n']);
for j = [1 3 4]
    gate = c.ber_thresholds_w(j);
    for a = 1:numel(c.radii_m)
        r = c.radii_m(a);
        pairRows = o(o.radius_m==r & o.power_threshold_w==gate,:);
        f = pairRows(pairRows.method=="fixed",:);
        d = pairRows(pairRows.method=="delayed",:);
        fprintf(id,'| %.3g | %.5f | %.3g | %.3f%% | %.3f%% | %.2f%s / %.2f%s |\n', ...
            c.ber_targets(j),gate*1e6,r*1e3,100*f.mean_fraction_below,100*d.mean_fraction_below, ...
            f.longest_observed_run_s,edge_note(f.longest_run_touches_boundary), ...
            d.longest_observed_run_s,edge_note(d.longest_run_touches_boundary));
    end
end
g0 = c.ber_thresholds_w(1);
z = change(change.radius_m==min(c.radii_m) & change.power_threshold_w==g0 & change.method_minus_fixed=="delayed",:);
a = 100*z.mean_outage_fraction_change;
b = 100*z.paired_ci95_half;
fprintf(id,['\n† 表示最长观测时段中有触及序列边界的事件。\n\n' ...
    '在 0.55 mm 孔径、BER 0.1 对应的 %.4g µW 门限，40 ms 跟踪相对固定的低功率占比差为 %.4g 个百分点，' ...
    '五种子 95%% 区间 [%.4g, %.4g] 个百分点。\n\n' ...
    '## 用相同平均功率比较闪烁\n\n' ...
    '单独对照令每条序列的功率形状为 P(t)/E[P]，再乘共同的示例平均功率 20、40 或 60 µW。' ...
    '分别用 OOK 判决模型计算等均值序列的 BER 与完全恒定功率的 BER。差值是当前模型下的波动惩罚。' ...
    '实际接收功率和门限结果始终使用原积分值。\n\n' ...
    '| 半径 (mm) | 方法 | 平均功率 40 µW 时的波动 BER 增量 |\n' ...
    '| ---: | --- | ---: |\n'],g0*1e6,a,a-b,a+b);
for r = [min(c.radii_m),3e-3]
    for m = [1 3]
        z = matched(abs(matched.radius_m-r)<1e-12 & matched.method==c.methods(m) & ...
            abs(matched.reference_mean_w-40e-6)<1e-18,:);
        fprintf(id,'| %g | %s | %.6g |\n',z.radius_m*1e3,c.labels(m),z.mean_fading_ber_penalty);
    end
end
fprintf(id,['\n本次比较条件于一幅共享散射平均图和同一光电接收噪声设定。' ...
    '改变孔径时沿用同一噪声模型。实际大孔径收集背景光的变化、探测器带宽以及真实掉链时长仍需标定。' ...
    '记录的 BER 属于所设判决模型下的期望误码概率。\n\n' ...
    '- [孔径扫描与等功率 BER](孔径扫描与等功率BER.png)\n' ...
    '- [功率门限与低功率时段](功率门限与连续低功率.png)\n' ...
    '- [孔径扫描汇总](孔径扫描汇总.csv)\n' ...
    '- [门限扫描与配对区间](门限占比配对差.csv)\n' ...
    '- [逐个连续低功率事件](示例BER门限连续低功率事件.csv)\n' ...
    '- [等均值 BER 对照](等均值BER汇总.csv)\n']);
end

function s = edge_note(touches)
s = '';
if touches, s='†'; end
end

function hex = sha256(path)
fid = fopen(path,'rb');
assert(fid>=0,'无法读取 %s。',path);
closer = onCleanup(@() fclose(fid)); %#ok<NASGU>
md = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(fid)
    data = fread(fid,2^20,'*int8');
    if ~isempty(data), md.update(data); end
end
hex = lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
end

