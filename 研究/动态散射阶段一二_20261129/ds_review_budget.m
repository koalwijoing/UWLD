function ds_review_budget()
folder=fileparts(mfilename('fullpath'));
out=fullfile(folder,'阶段二');
artifacts=[dir(fullfile(out,'analog_*.mat'));dir(fullfile(out,'stratified_*.mat'));dir(fullfile(out,'hybrid_*.mat'))];
assert(numel(artifacts)==24,'阶段二原始 MAT 文件数量不完整。');
runs=cell(1,numel(artifacts));
seen=zeros(numel(runs),3);
method=strings(numel(runs),1);
for i=1:numel(runs)
    runs{i}=load(fullfile(out,artifacts(i).name));
    a=runs{i};
    seen(i,:)=[a.seed,a.frame,a.cfg.packets];
    method(i)=a.method;
    expected=sum(a.result.score_w(:,1));
    total=sum(a.result.map_w,'all');
    assert(abs(expected-total)<1e-14*a.cfg.input_w && abs(a.result.closure_rel)<1e-10);
    assert(all(a.result.score_w>=0,'all'));
end
assert(height(unique(table(method,seen),'rows'))==numel(runs));
regions=["24 mm 方窗","3 mm 圆孔","0.55 mm 圆孔"];
seeded=table();
for i=1:numel(runs)
    seeded=[seeded;report(runs(i),regions)]; %#ok<AGROW>
end
writetable(seeded,fullfile(out,'逐种子统计.csv'),'Encoding','UTF-8');
summary=table();
groups=unique(table(method,seen(:,2),seen(:,3),'VariableNames',{'method','frame','N'}),'rows');
means=cell(height(groups),1);
seMap=cell(height(groups),1);
for j=1:height(groups)
    keep=method==groups.method(j) & seen(:,2)==groups.frame(j) & seen(:,3)==groups.N(j);
    assert(nnz(keep)==3,'每组需要三个种子。');
    r=runs(keep);
    summary=[summary;report(r,regions)]; %#ok<AGROW>
    g=cellfun(@(d)d.result.map_w,r,'UniformOutput',false);
    map=cat(3,g{:});
    means{j}=mean(map,3);
    seMap{j}=std(map,0,3)/sqrt(size(map,3));
end
groups.map_relative_l2_se_pct=100*cellfun(@(m,e)norm(e,'fro')/norm(m,'fro'),means,seMap);
writetable(summary,fullfile(out,'区域统计与预算.csv'),'Encoding','UTF-8');
writetable(groups,fullfile(out,'散射图独立精度.csv'),'Encoding','UTF-8');
save(fullfile(out,'均值图与标准误.mat'),'groups','means','seMap','-v7');

a=summary.method=="analog" & summary.snapshot_frame==1 & summary.per_seed_packets==98304;
h=summary.method=="hybrid" & summary.snapshot_frame==1 & summary.per_seed_packets==32768;
reference=summary(a,:);
validation=summary(h,:);
diff=validation.mean_w-reference.mean_w;
sd=hypot(reference.se_w,validation.se_w);
ci=diff+[-1,1].*(1.96*sd);
compatible=abs(diff)<=3*sd;
equivalent=all(abs(ci)<=.30*reference.mean_w,2);
equivalence=table(regions.',reference.mean_w,validation.mean_w,diff,sd,ci(:,1),ci(:,2), ...
    diff./sd,compatible,equivalent,'VariableNames',{'region','reference_w','hybrid_w','hybrid_minus_analog_w', ...
    'independent_se_w','lo95_w','hi95_w','z','difference_within_three_se','equivalent_within_30_pct'});
writetable(equivalence,fullfile(out,'独立普通MC相容性.csv'),'Encoding','UTF-8');

paired=table();
for f=[0,2]
    baseline=cellfun(@(r)r.result.score_w,runs(method=="hybrid" & seen(:,2)==f & seen(:,3)==32768),'UniformOutput',false);
    dynamic=cellfun(@(r)r.result.score_w,runs(method=="hybrid" & seen(:,2)==1 & seen(:,3)==32768),'UniformOutput',false);
    seedsA=seen(method=="hybrid" & seen(:,2)==f & seen(:,3)==32768,1);
    seedsB=seen(method=="hybrid" & seen(:,2)==1 & seen(:,3)==32768,1);
    [seedsA,ia]=sort(seedsA);
    [seedsB,ib]=sort(seedsB);
    assert(isequal(seedsA,seedsB));
    delta=vertcat(dynamic{ib})-vertcat(baseline{ia});
    nw=size(delta,1);
    diffEss=sum(abs(delta),1).^2./sum(delta.^2,1);
    nonzero=sum(abs(delta)>eps(1e-6),1);
    estimate=sum(delta,1)/3;
    se=sqrt(nw)*std(delta,0,1)/3;
    se(diffEss<10 | nonzero<10)=NaN;
    paired=[paired;table(repmat(f,3,1),regions.',estimate.',se.',nonzero.',diffEss.', ...
        (estimate-1.96*se).',(estimate+1.96*se).', ...
        'VariableNames',{'comparison_frame_0_straight_2_later','region','frame1_minus_comparison_w', ...
        'paired_se_w','changed_score_history_count','absolute_difference_ess','lo95_w','hi95_w'})]; %#ok<AGROW>
end
writetable(paired,fullfile(out,'直线及时间公共随机数配对.csv'),'Encoding','UTF-8');
stage=struct('radius3_rse_pass',all(summary.rse_pct(summary.method=="hybrid" & summary.per_seed_packets==32768 ...
    & summary.snapshot_frame>0 & summary.region==regions(2))<=10), ...
    'radius3_statistical_compatibility_t0',compatible(2), ...
    'radius3_equivalence_30pct_t0',equivalent(2), ...
    'square_rse_pass',all(summary.rse_pct(h & summary.region==regions(1))<=5), ...
    'radius055_rse_pass',all(summary.rse_pct(h & summary.region==regions(3))<=10), ...
    'paired_uncertainty_all_regions',all(isfinite(paired.paired_se_w)));
fd=fopen(fullfile(out,'阶段二门槛.json'),'w','n','UTF-8');
fprintf(fd,'%s\n',jsonencode(stage,'PrettyPrint',true));
fclose(fd);
plot_results(out,summary,regions);
disp(equivalence);
disp(stage);
end

function t=report(runs,region)
cfg=runs{1};
n=cfg.cfg.packets;
S=numel(runs);
W=cellfun(@(a)a.result.score_w,runs,'UniformOutput',false);
x=vertcat(W{:})*n; % 每父包改为发射系统功率尺度，均值直接是区域功率。
perSeed=cellfun(@(a)sum(a.result.score_w,1),runs,'UniformOutput',false);
m=mean(x,1);
se=std(x,0,1)/sqrt(size(x,1));
nonzero=sum(x>0,1);
se(nonzero==0)=NaN;
seedSe=std(vertcat(perSeed{:}),0,1)/sqrt(S);
if S==1, seedSe(:)=NaN; end
ess=sum(x,1).^2./sum(x.^2,1);
maxShare=max(x,[],1)./sum(x,1);
actual=cellfun(@(a)a.result.analog_hits,runs,'UniformOutput',false);
actual=sum(vertcat(actual{:}),1);
cpu=sum(cellfun(@(r)r.cpuSec,runs));
elapsed=sum(cellfun(@(r)r.wallSec,runs));
t=table(repmat(cfg.method,3,1),repmat(cfg.frame,3,1),repmat(n,3,1),repmat(S,3,1), ...
    region.',actual.',nonzero.',m.',se.',seedSe.',100*(se./m).', ...
    max(0,m-1.96*se).',(m+1.96*se).',ess.',maxShare.', ...
    repmat(cpu,3,1),repmat(elapsed,3,1),((m./se).^2/cpu).', ...
    'VariableNames',{'method','snapshot_frame','per_seed_packets','number_seeds','region','analog_hits', ...
    'scoring_histories','mean_w','se_w','between_seed_se_w','rse_pct','approx_lo95_w','approx_hi95_w', ...
    'ess','max_history_share','cpu_s','sum_wall_s','relative_efficiency_per_cpu_s'});
end

function plot_results(out,stats,regions)
f=figure('Visible','off','Color','w','Position',[50 50 1250 490]);
cleanup=onCleanup(@()close(f)); %#ok<NASGU>
layout=tiledlayout(f,1,3,'Padding','loose','TileSpacing','compact');
title(layout,'5 m 区域散射功率统计精度 · 三个独立 MC 种子','FontName','Microsoft YaHei');
name=["analog","stratified","hybrid"];
label=["普通 MC","首次自由程分层","分层 + 曲线条件估计"];
threshold=[5,10,10];
for i=1:3
    a=nexttile(layout); hold(a,'on');
    a.XScale='log';
    a.YScale='log';
    for j=1:3
        k=stats.method==name(j) & stats.region==regions(i) & stats.snapshot_frame==1;
        d=sortrows(stats(k,:),'per_seed_packets');
        plot(a,d.per_seed_packets,d.rse_pct,'o-','LineWidth',1.2,'DisplayName',label(j));
    end
    yline(a,threshold(i),'--','DisplayName','目标线');
    title(a,regions(i));
    xlabel(a,'每种子父包数');
    ylabel(a,'相对标准误 (%)');
    grid(a,'on');
    if i==3, legend(a,'Location','best'); end
end
exportgraphics(f,fullfile(out,'区域功率统计精度.png'),'Resolution',140);
end
