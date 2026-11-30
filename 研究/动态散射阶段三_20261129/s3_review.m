function s3_review(which)
if nargin<1, which="all"; end
folder=fileparts(mfilename('fullpath'));
if which=="all" || which=="coverage"
    s3_coverage(folder);
end
if which=="all" || which=="halo"
    s3_halo(folder);
end
end

function s3_coverage(root)
out=fullfile(root,'剖面与覆盖');
contexts=dir(fullfile(out,'field_stats_*.mat'));
assert(numel(contexts)==4,'需要两波动种子各两个快照。');
pool=table();
coverage=table();
stats=table();
pairs=["native24","joined24";"joined24","joined48";"joined48","joined96"; ...
       "joined48","beta44_48";"joined48","beta43_48"];
cases=unique(pairs,'stable');
names=["24 mm 方窗","3 mm 圆孔","0.55 mm 圆孔"]';
for i=1:numel(contexts)
    d=load(fullfile(out,contexts(i).name));
    frame=1+round(d.t*d.p.fps);
    seed=d.p.wave_seed;
    casesHere=cell(numel(cases),1);
    for k=1:numel(cases)
        prefix=sprintf('wave%d_f%d_%s_*.mat',seed,frame,cases(k));
        f=dir(fullfile(out,prefix));
        assert(numel(f)==2);
        a=cell(2,1);
        for mc=1:2
            tmp=load(fullfile(out,f(mc).name),'trace');
            a{mc}=tmp.trace;
        end
        casesHere{k}=join_scores(a);
        a=casesHere{k};
        p=sum(a.score);
        m=p/2;
        se=sqrt(size(a.score,1))*std(a.score,0,1)/2;
        rse=100*se./m;
        c=100*a.excursion./p.';
        w=repmat(seed,3,1);
        t=repmat(d.t,3,1);
        rec=table(w,t,repmat(cases(k),3,1),names,m.',se.',rse.',c(:,1),c(:,2),c(:,3),c(:,4), ...
            repmat(a.closure,3,1),'VariableNames',{'wave_seed','time_s','case_name','region','power_w','se_w','rse_pct', ...
            'ever_xy8mm_pct','ever_xy12mm_pct','ever_xy24mm_pct','ever_xy48mm_pct','max_energy_closure_rel'});
        coverage=[coverage;rec]; %#ok<AGROW>
    end
    for k=1:size(pairs,1)
        a=casesHere{cases==pairs(k,1)};
        b=casesHere{cases==pairs(k,2)};
        assert(isequal(a.seeds,b.seeds));
        delta=b.score-a.score;
        baseline=mean(a.score,1);
        rel=mean(delta,1)./baseline;
        influence=(delta-a.score.*rel)./baseline;
        se=std(influence,0,1)/sqrt(size(delta,1));
        effective=sum(abs(delta),1).^2./sum(delta.^2,1);
        informational=effective>=10 & sum(abs(delta)>eps(1e-6),1)>=10;
        common=a.sharedWindow & b.sharedWindow & a.order==b.order;
        posRms=1e6*sqrt(mean(sum((a.position(common,1:2)-b.position(common,1:2)).^2,2)));
        ci=rel+[-1;1]*(1.96*se);
        ci(:,~informational)=NaN;
        baseRse=std(a.score,0,1)./baseline/sqrt(size(delta,1));
        eligible=informational & baseRse<=.10 & all(abs(ci)<=.05,1);
        rec=table(repmat(seed,3,1),repmat(d.t,3,1),repmat(pairs(k,1),3,1),repmat(pairs(k,2),3,1), ...
            names,1e9*sum(delta,1).'/2,100*rel.',100*ci(1,:).',100*ci(2,:).', ...
            effective.',informational.',eligible.',repmat(nnz(common),3,1),repmat(posRms,3,1), ...
            'VariableNames',{'wave_seed','time_s','base','candidate','region','difference_nw','difference_pct', ...
            'paired_lo95_pct','paired_hi95_pct','difference_ess','paired_information_reference','within_5_pct_reference', ...
            'matching_analog_window_paths','matching_analog_window_landing_rms_um'});
        pool=[pool;rec]; %#ok<AGROW>
    end
    s=d.statistics;
    for k=1:3
        stats=[stats;table(seed,d.t,k,s.core_delta_n_rms(k),s.core_dz_gradient_rms_m_inv(k), ...
            s.profile_integrals(k),s.axial_energy_factor(k),s.same_layer_zero_extended_correlation(k,3), ...
            s.common_core_max_delta_m,d.meta.outer_seed, ...
            'VariableNames',{'wave_seed','time_s','profile_id','core_delta_n_rms','core_axial_gradient_rms_m_inv', ...
            'projected_profile_integral','longitudinal_energy_factor','normalized_correlation_at_half_layer', ...
            'common_core_max_delta_m','outer_wave_seed'})]; %#ok<AGROW>
    end
end
writetable(pool,fullfile(out,'公共随机数配对.csv'),'Encoding','UTF-8');
writetable(coverage,fullfile(out,'分区功率与路径覆盖.csv'),'Encoding','UTF-8');
writetable(stats,fullfile(out,'代理场纵向统计.csv'),'Encoding','UTF-8');
target=pool(pool.region=="3 mm 圆孔",:);
assert(max(coverage.max_energy_closure_rel)<1e-10);
f=figure('Visible','off','Color','w','Position',[50 50 1230 580]);
cleanup=onCleanup(@()close(f)); %#ok<NASGU>
layout=tiledlayout(f,1,2,'Padding','compact');
a=nexttile(layout); hold(a,'on'); grid(a,'on');
for k=1:5
    idx=target.base==pairs(k,1) & target.candidate==pairs(k,2);
    u=target(idx,:);
    [~,ix]=sortrows([u.wave_seed,u.time_s]);
    u=u(ix,:);
    x=(1:height(u))-.3+.15*(k-1);
    mid=u.difference_pct;
    line=errorbar(a,x,mid,mid-u.paired_lo95_pct,u.paired_hi95_pct-mid,'o','LineStyle','none');
    plot(a,x(~isfinite(u.paired_lo95_pct)),mid(~isfinite(u.paired_lo95_pct)),'x','Color',line.Color,'HandleVisibility','off');
    line.DisplayName=string(pairs(k,1)+" → "+pairs(k,2));
end
yline(a,0,'HandleVisibility','off');
xticks(a,1:4); xticklabels(a,{'638000 / 0 s','638000 / 0.8 s','638001 / 0 s','638001 / 0.8 s'});
ylabel(a,'3 mm 散射功率配对差 (%)');
title(a,'圆点为配对近似区间，叉号为信息不足');
legend(a,'Location','best','Interpreter','none');
a=nexttile(layout); hold(a,'on'); grid(a,'on');
u=coverage(coverage.region=="24 mm 方窗",:);
labels=["joined24","joined48","joined96"];
for k=1:3
    rows=u(u.case_name==labels(k),:);
    [~,ix]=sortrows([rows.wave_seed,rows.time_s]);
    rows=rows(ix,:);
    plot(a,(1:4)+.08*(k-2),rows.ever_xy12mm_pct,'o','DisplayName',labels(k));
end
ylabel(a,'路径曾超出 ±12 mm 的入窗功率占比 (%)');
xticks(a,1:4); xticklabels(a,{'638000 / 0 s','638000 / 0.8 s','638001 / 0 s','638001 / 0.8 s'});
title(a,'以相同 ±12 mm 阈值检查路径覆盖');
legend(a,'Location','best','Interpreter','none');
exportgraphics(f,fullfile(out,'代理场敏感性与覆盖.png'),'Resolution',150);
fprintf('PASS paired checks for %d cases; 3 mm groups meeting 5%% local criterion: %d/%d.\n', ...
    height(pool),nnz(target.within_5_pct_reference),height(target));
end

function a=join_scores(r)
[~,i]=sort(cellfun(@(x)x.mc_seed,r));
r=r(i);
x=r{1}.rows;
y=r{2}.rows;
a=struct('score',[x.score_w;y.score_w],'seeds',[r{1}.mc_seed;r{2}.mc_seed], ...
    'excursion',x.path_excursion_scattered_w+y.path_excursion_scattered_w, ...
    'closure',max(abs([x.closure_rel,y.closure_rel])), ...
    'position',[x.position_m;y.position_m],'order',[x.order;y.order], ...
    'sharedWindow',false(size([x.order;y.order])));
d=[x.direction;y.direction];
a.sharedWindow=a.order>0 & [x.status;y.status]==1 & d(:,3)>=cosd(r{1}.config.fov_deg) ...
    & all(abs(a.position(:,1:2))<r{1}.config.window_m/2,2);
end

function s3_halo(root)
out=fullfile(root,'光晕专项');
caseNames=["iid8","iid32","product32"];
n=288;
map=zeros(n,n,3,numel(caseNames));
raw=cell(3,numel(caseNames));
rows=table();
for k=1:numel(caseNames)
    for r=1:3
        d=load(fullfile(out,sprintf('%s_%d.mat',caseNames(k),652100+r)));
        assert(abs(sum(d.r.map_w,'all')-sum(d.r.score_w(:,1)))<1e-14*d.config.input_w);
        raw{r,k}=d;
        map(:,:,r,k)=d.r.map_w;
        if k>1
            base=raw{r,1};
            assert(isequal(base.r.position_m,d.r.position_m) && isequal(base.r.order,d.r.order));
        end
    end
end
x=((0:n-1)-n/2+.5)*.024/n;
[X,Y]=meshgrid(x,x);
C=abs(X)<=.003 & abs(Y)<=.003;
for k=1:numel(caseNames)
    m=map(:,:,:,k);
    meanMap=mean(m,3);
    seMap=std(m,0,3)/sqrt(3);
    full=norm(seMap,'fro')/norm(meanMap,'fro');
    cost=sum(cellfun(@(d)d.cpu_s,raw(:,k)));
    scores=cellfun(@(d)d.r.score_w,raw(:,k),'UniformOutput',false);
    score=vertcat(scores{:});
    se=sqrt(size(score,1))*std(score,0,1)/3;
    power=sum(score,1)/3;
    rows=[rows;table(caseNames(k),100*full,100*norm(seMap(C))/norm(meanMap(C)), ...
        100*norm(seMap(~C))/norm(meanMap(~C)),sum(meanMap,'all'),100*se(1)/power(1), ...
        power(2),100*se(2)/power(2),cost,1/(cost*full^2),...
        'VariableNames',{'design','whole_l2_rse_pct','core_l2_rse_pct','outside_core_l2_rse_pct', ...
        'window_power_w','window_power_rse_pct','radius3_power_w','radius3_power_rse_pct','cpu_s','relative_image_efficiency'})]; %#ok<AGROW>
end
writetable(rows,fullfile(out,'方向采样对照.csv'),'Encoding','UTF-8');
save(fullfile(out,'三设计按种子功率图.mat'),'map','x','caseNames');
f=figure('Visible','off','Color','w','Position',[50 50 1150 560]);
cleanup=onCleanup(@()close(f)); %#ok<NASGU>
layout=tiledlayout(f,2,3,'Padding','loose');
meanMap=reshape(mean(map,3),n,n,3)/(.024/n)^2;
for k=1:3
    a=nexttile(layout);
    imagesc(a,x*1000,x*1000,meanMap(:,:,k)); axis(a,'image','xy');
    clim(a,[0,max(meanMap,[],'all')]);
    title(a,caseNames(k)); cb=colorbar(a); cb.Label.String='W/m²';
    xlabel(a,'x (mm)'); ylabel(a,'y (mm)');
end
a=nexttile(layout,[1 3]);
bar(a,categorical(caseNames,caseNames),[rows.whole_l2_rse_pct,rows.core_l2_rse_pct,rows.outside_core_l2_rse_pct]);
yline(a,10,'--','10% 目标'); legend(a,{'全图','中心方区','其余区域'},'Location','southoutside','Orientation','horizontal');
ylabel(a,'图像 L2 标准误 (%)'); grid(a,'on');
exportgraphics(f,fullfile(out,'方向采样与光晕精度.png'),'Resolution',150);
disp(rows);
end
