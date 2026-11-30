function ds_verify_saved_data(out)
% 从归档的原始父包得分独立聚合，不继续输运。
cfg=readtable(fullfile(out,'区域统计与预算.csv'),'TextType','string','Encoding','UTF-8');
base=cfg(cfg.snapshot_frame==1 & cfg.method=="hybrid" & cfg.per_seed_packets==32768,:);
sumScore=zeros(1,3); sumSquare=zeros(1,3); sumConditional=zeros(1,3);
maps=zeros(288,288,3);
loops=dir(fullfile(out,'hybrid_6504*_N32768_f1.mat'));
assert(numel(loops)==3);
count=0;
for i=1:numel(loops)
    a=load(fullfile(out,loops(i).name));
    r=a.result;
    sumScore=sumScore+sum(r.score_w,1);
    sumSquare=sumSquare+sum(r.score_w.^2,1);
    sumConditional=sumConditional+sum(r.conditional_score_w,1);
    count=count+size(r.score_w,1);
    maps(:,:,i)=r.map_w;
    assert(abs(r.realized_input_w-sum(r.launch_weight)*a.cfg.input_w/a.cfg.packets)<1e-17);
end
avg=sumScore/3;
se=sqrt(count*(sumSquare-sumScore.^2/count)/(count-1))/3;
assert(max(abs(avg-base.mean_w.'))<1e-18 && max(abs(se-base.se_w.'))<1e-18);
fprintf('PASS independent aggregate for final hybrid power and SE\n');
d=table(base.region,(sumConditional./sumScore).', ...
    'VariableNames',{'region','fraction_from_terminal_conditional'});
writetable(d,fullfile(out,'条件估计占接收功率比例.csv'),'Encoding','UTF-8');
stats=zeros(4,2);
for i=1:4
    n=[288 144 96 48];
    bin=288/n(i);
    grid=reshape(sum(sum(reshape(maps,bin,n(i),bin,n(i),3),1),3),n(i),n(i),3);
    masses=reshape(sum(grid,[1,2]),[],1);
    assert(max(abs(masses-reshape(sum(maps,[1,2]),[],1)))<1e-17);
    stats(i,:)=[n(i),100*norm(std(grid,0,3)/sqrt(3),'fro')/norm(mean(grid,3),'fro')];
end
writetable(array2table(stats,'VariableNames',{'grid','map_relative_l2_se_pct'}), ...
    fullfile(out,'保守重分箱空间诊断.csv'),'Encoding','UTF-8');
disp(d);
disp(stats);
end
