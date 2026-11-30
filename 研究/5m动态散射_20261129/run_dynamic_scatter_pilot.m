function run_dynamic_scatter_pilot()
% MATLAB R2025a. 在本目录下分配本轮输出，不使用生产缓存。
folder=fileparts(mfilename('fullpath'));
root=fileparts(fileparts(folder));
addpath(root);
out=fullfile(folder,'结果');
assert(~isfolder(out),'结果目录已存在，请在独立副本中复算。');
mkdir(out);
p=uwld_defaults();
p.grid=288;
p.frames=3;
p.fps=1.25;  % 仅取三个相隔 0.8 s 的物理快照。
p.wave_seed=638000;
p.mc_seed=649101;
p.mc_count=3;
p.packets=8192;
p.nee=false;
p.subharmonic_levels=0;
steps=8;
seeds=p.mc_seed+(0:p.mc_count-1);
protocol=struct('parameters',p,'mc_seeds',seeds,'steps_per_axial_layer',steps, ...
    'refined_steps_per_axial_layer',2*steps,'reference_se_pcnt',10, ...
    'paired_sparse_min_changed_histories',10, ...
    'description','固定一个波动种子，采样误差仅针对 MC 父历史。');
f=fopen(fullfile(out,'配置.json'),'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(protocol,'PrettyPrint',true));
fclose(f);
test=verify_dynamic_scatter(p);
tic
wave=uwld_wave(p,[],1:p.frames);
fprintf('PASS extracted %d actual phase-screen stacks in %.2f s\n',p.frames,toc);
n=p.grid;
X=wave.x_m(:);
dx=p.window_m/n;
x=X+dx/2;
edges=[X;X(end)+dx];
regions=["24 mm 方窗","3 mm 圆孔","0.55 mm 圆孔"];
radii=[p.main_radius_m,p.comparison_radius_m];
ballisticW=zeros(size(wave.power_w)); % 分量使用同一相位屏，射线零次散射不加入。
factor=exp(-(p.absorption+p.scattering)*p.distance_m);
ballistic=p.input_w*zeros(p.frames,3);
for k=1:p.frames
    raw=wave.power_w(:,:,k)*factor;
    tmp=(raw+circshift(raw,-1,2))/2;
    ballisticW(:,:,k)=(tmp+circshift(tmp,-1,1))/2;
    ballistic(k,1)=sum(raw,'all');
    for j=1:2
        mask=uwld_disk_cells(X.',[X-dx/2;X(end)+dx/2].',dx,radii(j),[0,0]);
        ballistic(k,j+1)=sum(raw(mask.index).*mask.weight);
    end
end
straight=cell(1,numel(seeds));
moving=cell(p.frames,numel(seeds));
perSeed=table();
for s=1:numel(seeds)
    straight{s}=trace_dynamic_scatter(p,[],seeds(s),steps,true);
    perSeed=[perSeed; rows(straight{s},seeds(s),-1,regions,p.window_m)]; %#ok<AGROW>
    for k=1:p.frames
        t=tic;
        moving{k,s}=trace_dynamic_scatter(p,wave.phase_rad(:,:,:,k),seeds(s),steps,true);
        perSeed=[perSeed; rows(moving{k,s},seeds(s),wave.time_s(k),regions,p.window_m)]; %#ok<AGROW>
        fprintf('Seed %d t=%.2f s: %d/%d/%d scatter hits, %.2f s\n',seeds(s),wave.time_s(k), ...
            sum(moving{k,s}.score_w>0,1),toc(t));
    end
end

refined=trace_dynamic_scatter(p,wave.phase_rad(:,:,:,1),seeds(1),2*steps,true);
coarse=moving{1,1};
common=refined.score_w(:,1)>0 & coarse.score_w(:,1)>0;
stepDifference=struct('both_in_scattered_window',nnz(common), ...
    'window_landing_rms_um',1e6*sqrt(mean(sum((refined.position_m(common,1:2)-coarse.position_m(common,1:2)).^2,2))), ...
    'max_all_scattered_score_change_w',max(abs(sum(refined.score_w-coarse.score_w,1))), ...
    'changed_hit_by_region',sum(xor(refined.score_w>0,coarse.score_w>0),1), ...
    'max_ledger_closure_rel',max(abs([refined.closure_rel,perSeed.relative_energy_error.'])));

summary=table();
times=wave.time_s;
staticValues=join_scores(straight);
meanStatic=sum(staticValues,1)/numel(seeds);
p0=join_scores(moving(1,:));
scatterMaps=zeros(n,n,p.frames);
for k=1:p.frames
    mk=moving(k,:);
    maps=cellfun(@(r)r.map_w,mk,'UniformOutput',false);
    scatterMaps(:,:,k)=mean(cat(3,maps{:}),3);
    history=join_scores(mk);
    testRows=pair_rows(history,staticValues,p0,k,times(k),regions,ballistic,meanStatic,numel(seeds));
    summary=[summary;testRows]; %#ok<AGROW>
end
assert(max(abs(sum(wave.power_w,[1,2])/p.input_w-1),[],'all')<1e-10);
assert(stepDifference.max_ledger_closure_rel<1e-12);
check=struct('limiting_cases',test,'step_refinement',stepDifference, ...
    'wave_power_max_rel_error',max(abs(sum(wave.power_w,[1,2])/p.input_w-1),[],'all'));
writetable(summary,fullfile(out,'配对功率汇总.csv'),'Encoding','UTF-8');
writetable(perSeed,fullfile(out,'逐种子功率与能量.csv'),'Encoding','UTF-8');
jointMaps=ballisticW+scatterMaps;
assert(all(jointMaps>=0,'all'));
assert(max(abs(reshape(sum(jointMaps,[1,2]),[],1)-summary.joint_dynamic_w(summary.region==regions(1))))<1e-14);
save(fullfile(out,'配对父历史与光场.mat'),'p','seeds','straight','moving','refined','x','edges','times','ballisticW','scatterMaps','jointMaps','check','-v7.3');
f=fopen(fullfile(out,'验证.json'),'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(check,'PrettyPrint',true));
fclose(f);
plot_dynamic_scatter_pilot(out);
fprintf('PASS phase-driven ray transport, region scoring, paired statistics, and component ledger\n');
end

function scores=join_scores(runs)
scores=cellfun(@(r)r.score_w,runs,'UniformOutput',false);
scores=vertcat(scores{:});
end

function t=rows(r,seed,time,region,window)
score=r.score_w;
count=sum(score>0,1).';
total=sum(score,1).';
m=size(score,1);
se=sqrt(m)*std(score,0,1).';
se(count==0)=NaN;
ess=total.^2./sum(score.^2,1).';
temp=sum(score.*(r.peak_xy_m>window/3 & r.peak_xy_m<window/2),1).';
outside=sum(score.*(r.peak_xy_m>=window/2),1).';
t=table(repmat(seed,3,1),repmat(time,3,1),region.',count,total,se,ess, ...
    r.direct_w.',temp./total,outside./total,repmat(r.absorbed_w,3,1), ...
    repmat(r.forward_w,3,1),repmat(r.backward_w,3,1),repmat(sum(r.order),3,1), ...
    repmat(r.closure_rel,3,1),'VariableNames',{'mc_seed','snapshot_s','region','scatter_hits','scatter_w', ...
    'history_se_w','ess','ray_direct_diagnostic_w','taper_only_share','outside_support_share', ...
    'absorbed_w','forward_w','backward_w','collision_events','relative_energy_error'});
end

function t=pair_rows(history,straight,first,k,time,region,ballistic,meanStatic,S)
m=size(history,1);
total=sum(history,1)/S;
absoluteSE=sqrt(m)*std(history,0,1)/S;
absoluteSE(sum(history>0,1)==0)=NaN;
dt=history-first;
d0=history-straight;
deltaTime=sum(dt,1)/S;
deltaStraight=sum(d0,1)/S;
seTime=sqrt(m)*std(dt,0,1)/S;
seStraight=sqrt(m)*std(d0,0,1)/S;
countTime=sum(xor(history>0,first>0),1);
countStraight=sum(xor(history>0,straight>0),1);
seTime(countTime<10)=NaN;
seStraight(countStraight<10)=NaN;
maxEmpty=pseudo_upper(sum(history>0,1),m);
pb=ballistic(k,:);
t=table(repmat(time,3,1),region.',sum(history>0,1).',total.',absoluteSE.', ...
    (100*absoluteSE./total).',meanStatic.',deltaStraight.',seStraight.',countStraight.', ...
    deltaTime.',seTime.',countTime.',pb.',(pb+total).',(pb+meanStatic).',maxEmpty.', ...
    'VariableNames',{'time_s','region','scatter_hits','scatter_w','mc_se_w','mc_rse_pct', ...
    'straight_scatter_w','difference_from_straight_w','difference_from_straight_se_w', ...
    'different_hit_from_straight_count','difference_from_first_w','difference_from_first_se_w', ...
    'different_hit_from_first_count','ballistic_w','joint_dynamic_w','joint_static_w','zero_hit_95_probability_upper'});
end

function upper=pseudo_upper(count,n)
upper=nan(size(count));
upper(count==0)=-expm1(log(.05)/n);
end
