function plot_10m_mean_power_pair
out = fileparts(mfilename('fullpath'));
t = readtable(fullfile(out,'四档配对汇总.csv'),'TextType','string');
dynamic = sortrows(t(t.branch=="dynamic",:),'noise_uA');
constant = sortrows(t(t.branch=="constant_at_valid_frame_mean",:),'noise_uA');
assert(isequal(dynamic.noise_uA,constant.noise_uA));
f = figure('Visible','off','Color','white','Position',[50 50 1300 450]);
layout = tiledlayout(f,1,3,'TileSpacing','compact','Padding','compact');
fields = ["ook_ber","ldpc_ber","word_error_rate"];
titles = ["未编码 OOK","LDPC 译码后","LDPC 码字"];
labels = ["比特误码率 (%)","信息比特误码率 (%)","有误码的码字占比 (%)"];
x = (1:height(dynamic)).';
for i = 1:numel(fields)
    ax = nexttile(layout);
    barGroups = bar(ax,x,100*[dynamic.(fields(i)),constant.(fields(i))],.74);
    barGroups(1).FaceColor = '#146D79';
    barGroups(2).FaceColor = '#D18648';
    set(ax,'FontName','Microsoft YaHei','FontSize',11);
    title(ax,titles(i)); ylabel(ax,labels(i));
    xlabel(ax,'判决噪声 RMS (µA)');
    xticks(ax,x); xticklabels(ax,compose('%.2f',dynamic.noise_uA));
    ylim(ax,[0,1.10*max(100*[dynamic.(fields(i));constant.(fields(i))])]);
    grid(ax,'on');
    if i==1
        legend(ax,{'原始动态功率','等平均恒定功率'},'Location','northwest');
    end
end
title(layout,'10 m · 3 mm 接收半径 · 同帧、同噪声的两组配对回放');
exportgraphics(f,fullfile(out,'动态与等均功率配对.png'),'Resolution',180);
close(f);
fprintf('PASS paired comparison figure exported\n');
end

