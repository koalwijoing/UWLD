function plot_dynamic_scatter_pilot(out)
% 从原始结果重绘，不再次启动光子追迹。
r=load(fullfile(out,'配对父历史与光场.mat'),'x','times','scatterMaps','jointMaps');
x=r.x;
t=r.times;
scatterMaps=r.scatterMaps;
jointMaps=r.jointMaps;
summary=readtable(fullfile(out,'配对功率汇总.csv'),'TextType','string','Encoding','UTF-8');
regions=unique(summary.region,'stable');
f=figure('Visible','off','Color','w','Position',[30,30,1200,700]);
cleanup=onCleanup(@()close(f)); %#ok<NASGU>
layout=tiledlayout(f,2,3,'Padding','loose','TileSpacing','compact');
title(layout,'5 m 散射光晕与双孔径功率（诊断）','FontName','Microsoft YaHei');
dx=x(2)-x(1);
upper=max(scatterMaps,[],'all')/dx^2;
for j=1:3
    ax=nexttile(layout);
    imagesc(ax,x*1e3,x*1e3,scatterMaps(:,:,j)/dx^2);
    axis(ax,'image','xy');
    colorbar(ax);
    clim(ax,[0,upper]);
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    title(ax,sprintf('散射（W/m²），t = %.1f s',t(j)),'FontName','Microsoft YaHei');
end
for j=1:3
    ax=nexttile(layout);
    rows=summary(summary.region==regions(j),:);
    errorbar(ax,t,rows.scatter_w*1e6,rows.mc_se_w*1e6,'o','LineWidth',1.3);
    hold(ax,'on');
    yline(ax,rows.straight_scatter_w(1)*1e6,'--');
    xlabel(ax,'物理快照时间 (s)');
    ylabel(ax,'散射功率 (µW)');
    title(ax,regions(j),'FontName','Microsoft YaHei');
    grid(ax,'on');
end
ax=nexttile(layout,4);
legend(ax,{'曲线路径 ±1 SE','直线路径参考'},'Location','best','FontName','Microsoft YaHei');
exportgraphics(f,fullfile(out,'5m动态散射快照与功率.png'),'Resolution',150);

clf(f);
layout=tiledlayout(f,1,3,'Padding','loose','TileSpacing','compact');
title(layout,'5 m 联合光场 · 动态弹道与动态散射','FontName','Microsoft YaHei');
upper=max(jointMaps,[],'all')/dx^2;
for j=1:3
    ax=nexttile(layout);
    imagesc(ax,x*1e3,x*1e3,jointMaps(:,:,j)/dx^2);
    axis(ax,'image','xy');
    xlim(ax,[-4,4]); ylim(ax,[-4,4]);
    clim(ax,[0,upper]); colorbar(ax);
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    title(ax,sprintf('t = %.1f s（W/m²）',t(j)),'FontName','Microsoft YaHei');
end
exportgraphics(f,fullfile(out,'5m三时刻联合光场.png'),'Resolution',150);
end
