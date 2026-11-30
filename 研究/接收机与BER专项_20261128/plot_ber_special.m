function plot_ber_special
out = fileparts(mfilename('fullpath'));
data = readtable(fullfile(out,'BER功率噪声汇总.csv'),'TextType','string');
archive = readtable(fullfile(out,'10m回放汇总.csv'),'TextType','string');
constant = readtable(fullfile(out,'LDPC定功率工作点.csv'));

fig = figure('Visible','off','Color','w','Position',[100 100 1500 650], ...
    'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
closer = onCleanup(@()close(fig));
tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile;
hold(ax,'on');
sigmas = unique(data.sigma_uA);
colors = lines(numel(sigmas));
for j = 1:numel(sigmas)
    t = sortrows(data(data.sigma_uA==sigmas(j),:),'power_on_uW');
    y = t.analytic_ber;
    y(y<1e-8) = NaN;
    plot(ax,t.power_on_uW,y,'Color',colors(j,:),'LineWidth',1.9, ...
        'DisplayName',sprintf('σ = %.2g µA',sigmas(j)));
    pos = t.known_threshold_errors>0;
    plot(ax,t.power_on_uW(pos),t.known_ber(pos),'o','Color',colors(j,:), ...
        'MarkerSize',4,'LineStyle','none','HandleVisibility','off');
    plot(ax,t.power_on_uW(~pos),t.known_zero_errors_upper95(~pos),'v', ...
        'Color',colors(j,:),'MarkerSize',3.8,'LineStyle','none','HandleVisibility','off');
end
xscale(ax,'log'); yscale(ax,'log');
ylim(ax,[1e-7,.6]); xlim(ax,[1 100]);
grid(ax,'on');
xlabel(ax,'接收“1”电平功率（µW）');
ylabel(ax,'未编码 BER');
title(ax,{'恒定功率与等效判决噪声','实线为解析值 · 圆点为模拟 · 倒三角为零误码试验 95% 上界'});
legend(ax,'Location','southwest');

ax = nexttile;
t = sortrows(archive(archive.noise_model=="equivalent",:),'sigma_uA');
x = t.sigma_uA;
hold(ax,'on');
plot(ax,x,100*t.analytic_ber,'--','Color',[.5 .56 .60],'LineWidth',1.4,'DisplayName','已知中点解析');
plot(ax,x,100*t.ook_ber,'-o','Color','#077F82','LineWidth',2.4, ...
    'MarkerFaceColor','w','DisplayName','逐比特 OOK');
plot(ax,x,100*t.info_ber,'-s','Color','#C25C30','LineWidth',2.1, ...
    'MarkerFaceColor','w','DisplayName','LDPC 信息比特');
xscale(ax,'log');
xlim(ax,[.05 2]); ylim(ax,[0 52]); grid(ax,'on');
xticks(ax,x);
xlabel(ax,'等效判决噪声 RMS（µA）');
ylabel(ax,'误码率（%）');
title(ax,{'10 m 历史仿真回放','3 mm 半径 · 沿用上一帧 · 96 个共同有效帧'});
legend(ax,'Location','northwest');
exportgraphics(fig,fullfile(out,'BER功率与噪声曲线.png'),'Resolution',200);
clear closer

fig = figure('Visible','off','Color','w','Position',[100 100 1340 590], ...
    'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
closer = onCleanup(@()close(fig)); %#ok<NASGU>
tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile;
plot_groups(ax,sortrows(constant,{'power_on_uW','sigma_uA'}),'定功率 LDPC 1/2');
ax = nexttile;
hold(ax,'on');
plot(ax,t.sigma_uA,100*t.word_failure_rate,'-s','LineWidth',2,'Color','#C25C30');
xscale(ax,'log'); xlim(ax,[.05 2]); ylim(ax,[-1 102]); xticks(ax,t.sigma_uA);
grid(ax,'on');
xlabel(ax,'等效判决噪声 RMS（µA）'); ylabel(ax,'含译码错误的码字（%）');
title(ax,{'10 m 动态归档','每档 3 个接收种子，固定一个波动光场'});
exportgraphics(fig,fullfile(out,'LDPC译码工作点.png'),'Resolution',200);
fprintf('PASS BER and LDPC figures exported\n');
end

function plot_groups(ax,t,label)
point = t.power_on_uW./t.sigma_uA;
[point,i]=sort(point);
scatter(ax,point,100*t.word_failure_rate(i),45,'filled','MarkerFaceColor','#077F82');
grid(ax,'on'); xscale(ax,'log');
ylim(ax,[-1 102]);
xlabel(ax,'P₁／σ（µW/µA，相同响应度和耦合）');
ylabel(ax,'含译码错误的码字（%）');
title(ax,{label,'每个工作点 3 个随机种子，合计 18 个码字'});
end
