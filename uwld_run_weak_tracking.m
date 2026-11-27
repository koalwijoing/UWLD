function uwld_run_weak_tracking(part)
% 运行 10 m 弱光跟踪试验。输入光场须已按实验协议生成。
arguments
    part (1,1) string {mustBeMember(part,["all","development","holdout","summary"])} = "all"
end
root = fileparts(mfilename('fullpath'));
out = fullfile(root,'结果','弱光跟踪验证_20261125');
ref = fullfile(root,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38');
if ismember(part,["all","development"])
    evaluate(ref,"development","axis","medium",out);
end
if ismember(part,["all","holdout"])
    for seed = [716501 716502]
        folder = fullfile(out,'inputs',"seed"+seed);
        evaluate(folder,"holdout","axis","medium",out);
        evaluate(folder,"holdout","offset","medium",out);
        evaluate(folder,"holdout","offset","low",out);
    end
end
if ismember(part,["all","holdout","summary"])
    summarize_holdouts(out);
end
end

function summarize_holdouts(out)
seeds = [716501 716502];
views = ["axis_medium","offset_medium","offset_low"];
methods = ["fixed","previous","velocity","guarded"];
tables = cell(3,2);
counts = zeros(2,4,3);
for v=1:numel(views)
    for j=1:numel(seeds)
        archive = fullfile(out,"holdout_"+seeds(j)+"_"+views(v));
        T = readtable(fullfile(archive,'序列汇总.csv'),'TextType','string');
        T.view_and_dose = repmat(views(v),height(T),1);
        tables{v,j} = T;
        for m=1:numel(methods)
            selected = T.method==methods(m) & T.radius_m==.003;
            assert(nnz(selected)==1 && T.eligible_frames(selected)==98);
            counts(j,m,v) = T.lost_frames(selected);
        end
    end
end
writetable(vertcat(tables{:}),fullfile(out,'独立验证双孔径汇总.csv'),'Encoding','UTF-8');
fig = figure('Visible','off','Color','white','Position',[100 100 1140 425]);
cleanup = onCleanup(@() close(fig));
tl = tiledlayout(fig,1,3,'TileSpacing','compact');
titles = ["全窗 · 中信号","偏轴 · 中信号","偏轴 · 低信号"];
colors = [.60 .62 .64; .18 .46 .69; .83 .43 .19; .08 .46 .35];
for v=1:3
    ax=nexttile; b=bar(ax,counts(:,:,v),'grouped');
    for m=1:numel(b), b(m).FaceColor=colors(m,:); end
    ylim([0 102]); yticks([0 25 50 75 98]); grid on; title(titles(v));
    xticklabels(string(seeds)); xlabel('独立波动种子');
    if v==1, ylabel('失跟帧数（每条 98 个评分帧）'); end
end
lg=legend(b,'固定在接收窗中心','沿用上一帧','匀速预测','新跟踪方法','Orientation','horizontal');
lg.Layout.Tile='south'; title(tl,'10 m 独立验证 · 3 mm 接收半径');
exportgraphics(fig,fullfile(out,'独立验证失跟帧数.png'),'Resolution',160);
end

function evaluate(folder,split,viewName,dose,out)
data = uwld_load_results(folder);
r = data{1};
assert(r.parameters.distance_m==10 && r.parameters.grid==288 && numel(r.time_s)==100);
origin = [0 0];
if viewName == "offset"
    [r,origin] = receiver_crop(r);
end
name = split+"_"+r.wave_seeds(1)+"_"+viewName+"_"+dose;
dest = fullfile(out,name);
if ~isfolder(dest), mkdir(dest); end
d = uwld_current_replay_data(r,1,dose,[.003 .00055]);
g = uwld_guarded_tracker(d.camera_e,d.camera_axis_m,d.time_s);
z = uwld_guarded_scores(r,1,d,g.commands_m,5);
assert(isequaln(g.commands_m(2:end,:),fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
for f = [2,43,67]
    prefix = uwld_guarded_tracker(d.camera_e(:,:,1:f),d.camera_axis_m,d.time_s(1:f));
    assert(isequaln(g.commands_m(1:f,:),prefix.commands_m));
end
writetable(z.rows,fullfile(dest,'逐帧评分.csv'),'Encoding','UTF-8');
writetable(z.summary,fullfile(dest,'序列汇总.csv'),'Encoding','UTF-8');
writetable(z.events,fullfile(dest,'失跟与恢复.csv'),'Encoding','UTF-8');
obs = table(d.frame0+1,d.time_s,d.truth_xy_m(:,1),d.truth_xy_m(:,2), ...
    d.measured_xy_m(:,1),d.measured_xy_m(:,2),g.measurements_m(:,1),g.measurements_m(:,2), ...
    g.estimates_m(:,1),g.estimates_m(:,2),g.confidence_z,g.status, ...
    'VariableNames',{'frame','time_s','truth_x_m','truth_y_m','peak_x_m','peak_y_m', ...
    'candidate_x_m','candidate_y_m','estimate_x_m','estimate_y_m','peak_z','state'});
writetable(obs,fullfile(dest,'相机定位.csv'),'Encoding','UTF-8');
camera_e = d.camera_e; camera_axis_m = d.camera_axis_m;
metadata = struct('split',split,'seed',d.seed,'source_folder',string(folder), ...
    'view',viewName,'dose',dose,'receiver_origin_in_original_m',origin, ...
    'input_w',d.input_w,'camera_pitch_m',z.camera_pitch_m,'radii_m',d.radii_m, ...
    'loss_threshold_px',z.loss_threshold_px,'fps',d.fps,'guide_noise_seed',d.guide_noise_seed, ...
    'algorithm',g.config);
save(fullfile(dest,'相机与跟踪.mat'),'camera_e','camera_axis_m','obs','g','metadata','-v7');
fid = fopen(fullfile(dest,'配置.json'),'w','n','UTF-8');
assert(fid>=0); cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(metadata,'PrettyPrint',true));
if split=="development"
    m = z.rows.method=="velocity" & z.rows.radius_m==.003;
    assert(isequal(z.rows.frame(m & z.rows.outside_window),[44;45]));
    check = z.summary(z.summary.method=="velocity" & z.summary.radius_m==.003,:);
    assert(check.own_frames==96 && check.own_errors==1569290);
    plot_development(d,g,z,dest);
end
fprintf('SCORED %s\n',name);
end

function [r,origin] = receiver_crop(r)
% 从原光场截取偏轴接收窗口。各帧坐标变换相同，功率值逐像素直接取原值。
idx = 37:252;                    % 216 个原生像素，对应 18 mm
xIndex = idx+24; yIndex = idx-18;
originalAxis = r.x_m(:).';
dx = mean(diff(originalAxis));
origin = [mean(originalAxis(xIndex)),mean(originalAxis(yIndex))];
r.x_m = originalAxis(xIndex)-origin(1);
assert(max(abs(originalAxis(yIndex)-origin(2)-r.x_m))<dx*1e-8);
r.edges_m = [r.x_m-dx/2,r.x_m(end)+dx/2];
r.parameters.window_m = numel(idx)*dx;
r.parameters.grid = numel(idx);
r.scattering.map_w = r.scattering.map_w(yIndex,xIndex);
for j = 1:numel(r.waves)
    r.waves{j}.ballistic_map_w = r.waves{j}.ballistic_map_w(yIndex,xIndex,:);
end
% 旧归档里的固定孔径在原点。偏轴视窗的圆孔由原分辨率像素重新积分。
r.aperture_radii_m = [];
end

function plot_development(d,g,z,dest)
fig = figure('Visible','off','Color','white','Position',[50 50 1100 510]);
cleanup = onCleanup(@() close(fig));
tiledlayout(fig,1,2,'TileSpacing','compact');
nexttile; f=43;
imagesc(d.camera_axis_m*1e3,d.camera_axis_m*1e3,d.camera_e(:,:,f));
axis xy equal tight; colormap(gca,'gray'); hold on;
plot(d.truth_xy_m(f,1)*1e3,d.truth_xy_m(f,2)*1e3,'go','LineWidth',2,'MarkerSize',10);
plot(d.measured_xy_m(f,1)*1e3,d.measured_xy_m(f,2)*1e3,'rx','LineWidth',2,'MarkerSize',12);
plot(g.measurements_m(f,1)*1e3,g.measurements_m(f,2)*1e3,'c+','LineWidth',2,'MarkerSize',12);
title('第 43 帧带噪相机图'); xlabel('x (mm)'); ylabel('y (mm)');
legend('参考光心','原峰值连通域','空间滤波候选','Location','southoutside','Orientation','horizontal');
nexttile; hold on; grid on;
for method=["previous","velocity","guarded"]
    q=z.rows(z.rows.method==method & z.rows.radius_m==.003 & ismember(z.rows.frame,39:49),:);
    plot(q.frame,q.pointing_error_px,'-o','LineWidth',1.6);
end
yline(5,'k--'); set(gca,'YScale','log'); xlabel('帧号'); ylabel('本帧指向误差（像素，对数刻度）');
title('一次误定位如何影响后续指令'); legend('沿用上一帧','匀速预测','新跟踪方法','5 像素参考','Location','best');
exportgraphics(fig,fullfile(dest,'第43帧误定位与后续指令.png'),'Resolution',160);
end
