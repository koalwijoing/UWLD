function plot_10m_working_region
out = fileparts(mfilename('fullpath'));
t = readtable(fullfile(out,'10m工作区间汇总.csv'));
w = readtable(fullfile(out,'各波动种子工作区间.csv'));
f = figure('Visible','off','Color','w','Position',[100 100 1200 500]);
tiles = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(tiles);
hold(ax,'on');
a = plot(ax,t.noise_uA,100*t.ook_ber,'-o','Color','#126B78','LineWidth',1.9);
b = plot(ax,t.noise_uA,100*t.info_ber,'-s','Color','#B64D25','LineWidth',1.9);
title(ax,'未编码与译码后误码率');
ylabel(ax,'BER (%)');
legend(ax,[a,b],{'未编码 OOK','LDPC 1/2 信息比特'},'Location','northwest');
setup_axis(ax);
ax = nexttile(tiles);
hold(ax,'on');
seeds = unique(w.wave_seed);
colors = {'#126B78','#B64D25','#526692'};
for i = 1:numel(seeds)
    part = w(w.wave_seed==seeds(i),:);
    plot(ax,part.noise_uA,100*part.word_error_rate,'-o','Color',colors{i}, ...
        'LineWidth',1.5,'DisplayName',sprintf('波动种子 %d',seeds(i)));
end
plot(ax,t.noise_uA,100*t.word_error_rate,'k--','LineWidth',1.2,'DisplayName','按码字数汇总');
title(ax,'三个波动实现的译码表现');
ylabel(ax,'有误码的码字占比 (%)');
legend(ax,'Location','northwest');
setup_axis(ax);
title(tiles,'10 m 归档光场 · 3 mm 接收半径 · 沿用上一帧对准');
exportgraphics(f,fullfile(out,'10m通信工作区间.png'),'Resolution',180);
close(f);
fprintf('PASS working-region figure exported\n');
end

function setup_axis(ax)
set(ax,'XScale','log','FontName','Microsoft YaHei','FontSize',11);
xlim(ax,[.195,2.10]);
xticks(ax,[.2,.3,.35,.4,.5,1,2]);
grid(ax,'on');
xlabel(ax,'等效判决噪声 RMS (µA)');
end

