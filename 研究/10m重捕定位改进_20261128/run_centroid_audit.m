function run_centroid_audit()
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'frozen'),'-begin');
cfg = jsondecode(fileread(fullfile(root,'协议.json')));
source = strtrim(fileread(fullfile(root,'frozen','案例路径_10m.txt')));
A = load(fullfile(source,'仿真结果.mat'),'runs');
if iscell(A.runs), r = A.runs{1}; else, r = A.runs; end
scatter = r.scattering.map_w;
assert(isempty(intersect(cfg.wave_seeds,[r.wave_seeds(:);646120;646121;646122])));
opt = uwld_receiver_settings(r.parameters);
threshold = 2*sqrt(2)*opt.decision_noise_rms_a*erfcinv(2*cfg.power_threshold_ideal_ook_ber) ...
    /(opt.responsivity_a_w*opt.coupling);
radii = cfg.radii_mm*1e-3;
seeds = [cfg.development_wave_seed;cfg.wave_seeds];
old = readtable(fullfile(root,'frozen','开发轨迹.csv'),'Encoding','UTF-8');
trace = cell(numel(seeds),2);
rec = cell(numel(seeds),2);
comm = cell(numel(seeds),2);
diagnostic = [];
for k=1:numel(seeds)
    seed = seeds(k);
    cohort = "validation";
    waveRoot = root;
    if k==1
        cohort = "development";
        waveRoot = 'E:/UWLD/研究/10m新种子与失光重捕_20261128';
    end
    v = load(fullfile(waveRoot,sprintf('波动_%d.mat',seed)));
    assert(v.meta.seed==seed && size(v.ballistic_w,3)==cfg.frames);
    assert(max(abs(v.x_m-r.x_m))<1e-15 && max(abs(v.edge_m-r.edges_m))<1e-15);
    for j=1:2
        stress = j==2;
        d = uwld_reacquisition_frames(v,scatter,cfg,stress,threshold);
        [cmd,state,limited,score,estimate] = uwld_test_guarded_control(d.camera_e,d.camera_axis_m, ...
            d.time_s,v.edge_m,max(radii),@uwld_expanded_centroid);
        prefix = uwld_test_guarded_control(d.camera_e(:,:,1:52),d.camera_axis_m, ...
            d.time_s(1:52),v.edge_m,max(radii),@uwld_expanded_centroid);
        assert(isequaln(d.score,score) && isequal(cmd(1:52,:),prefix));
        assert(all(vecnorm(diff(cmd),2,2)<=0.025*diff(d.time_s)+1e-12));
        assert(all(cmd-max(radii)>=v.edge_m(1) & cmd+max(radii)<=v.edge_m(end),'all'));
        p = disk_power(v,d.maps_w,radii,cmd);
        assert(all(p(d.dark,:)==0,'all'));
        scenario = "natural";
        if stress, scenario = "stress"; end
        if k==1
            historic = old(old.wave_seed==seed & string(old.scenario)==scenario,:);
            assert(isequal(d.frame0,historic.frame0) && ...
                max(abs(d.command(:,1,4)-historic.filtered_guarded_x_m))<1e-12 && ...
                max(abs(d.power_w(:,4,1)-historic.filtered_guarded_r1_w))<1e-15);
        end
        oldErr = vecnorm(d.command(:,:,4)-d.truth,2,2);
        err = vecnorm(cmd-d.truth,2,2);
        N = numel(d.frame0);
        oldPower = reshape(d.power_w(:,4,:),N,[]);
        trace{k,j} = table(repmat(seed,N,1),repmat(cohort,N,1),repmat(scenario,N,1), ...
            d.frame0,d.time_s,d.eligible,d.dark,d.truth(:,1),d.truth(:,2),d.score, ...
            d.filtered(:,1),d.filtered(:,2),estimate(:,1),estimate(:,2), ...
            d.command(:,1,4),d.command(:,2,4),cmd(:,1),cmd(:,2),oldErr,err,d.state,state, ...
            d.limited,limited,oldPower(:,1),p(:,1),oldPower(:,2),p(:,2), ...
            'VariableNames',{'wave_seed','cohort','scenario','frame0','time_s','eligible','dark', ...
            'truth_x_m','truth_y_m','peak_score','r8_measure_x_m','r8_measure_y_m','r16_measure_x_m', ...
            'r16_measure_y_m','r8_command_x_m','r8_command_y_m','r16_command_x_m','r16_command_y_m', ...
            'r8_position_error_m','r16_position_error_m','r8_state','r16_state','r8_limited','r16_limited', ...
            'r8_power_R3mm_w','r16_power_R3mm_w','r8_power_R0p55mm_w','r16_power_R0p55mm_w'});
        comm{k,j} = receiver(d,oldPower(:,1),p(:,1),r.parameters,opt,cfg,seed,cohort,scenario,threshold);
        comm{k,j}.pointing_rms_m=[sqrt(mean(oldErr(d.eligible & ~d.dark).^2));sqrt(mean(err(d.eligible & ~d.dark).^2))];
        if stress
            rec{k,1} = events(d,cfg,oldErr,oldPower(:,1),d.state,d.limited,seed,cohort,8);
            rec{k,2} = events(d,cfg,err,p(:,1),state,limited,seed,cohort,16);
            if k==1
                diagnostic = analyze_first_return(d,estimate,root);
            end
        end
        fprintf('PAIRED_PASS %d %s\n',seed,scenario);
    end
end
T=vertcat(trace{:});
U=vertcat(rec{:});
C=vertcat(comm{:});
writetable(T,fullfile(root,'逐帧定位与功率.csv'),'Encoding','UTF-8');
writetable(U,fullfile(root,'重捕事件.csv'),'Encoding','UTF-8');
writetable(C,fullfile(root,'接收逐种子.csv'),'Encoding','UTF-8');
[G,S]=findgroups(C(:,{'cohort','scenario','centroid_radius_px'}));
for name=["frames","ook_errors","ook_bits","ldpc_errors","info_bits","bad_codewords","codewords","lit_below_power"]
    S.(name)=splitapply(@sum,C.(name),G);
end
S.pointing_rms_m=sqrt(splitapply(@mean,C.pointing_rms_m.^2,G));
S.ook_ber=S.ook_errors./S.ook_bits;
S.ldpc_ber=S.ldpc_errors./S.info_bits;
writetable(S,fullfile(root,'配对结果汇总.csv'),'Encoding','UTF-8');
fprintf('CENTROID_NUMERIC_PASS\n');
draw_figures(T,diagnostic,root,cfg);
fprintf('CENTROID_FIGURES_SAVED\n');
end

function out=disk_power(v,maps,radii,cmd)
out=NaN(size(maps,3),numel(radii));
dx=mean(diff(v.x_m));
for a=1:numel(radii)
    for i=1:size(maps,3)
        cellweights=uwld_disk_cells(v.x_m,v.edge_m,dx,radii(a),cmd(i,:));
        assert(~isempty(cellweights.index));
        image=maps(:,:,i);
        out(i,a)=sum(cellweights.weight.*image(cellweights.index));
    end
end
end

function T=receiver(d,p8,p16,p,opt,cfg,seed,cohort,scenario,threshold)
power=[p8 p16];
ok=d.eligible;
assert(all(isfinite(power(ok,:)),'all'));
o=uwld_replay_ook(power,d.frame0,seed,ok,cfg.fps,p.input_w,opt);
l=uwld_replay_ook_ldpc(power,d.frame0,seed,ok,cfg.fps,p.input_w,cfg.code_rate,opt);
lit=ok & ~d.dark;
T=table([seed;seed],repmat(cohort,2,1),repmat(scenario,2,1),[8;16],repmat(nnz(ok),2,1), ...
    o.total_errors(:),repmat(o.total_payload_bits,2,1),l.total_errors_ldpc(:), ...
    repmat(l.config.info_bits,2,1),l.codeword_failures(:),repmat(l.config.codewords,2,1), ...
    sum(power(lit,:)<threshold,1).',mean(power(lit,:),1).', ...
    'VariableNames',{'wave_seed','cohort','scenario','centroid_radius_px','frames','ook_errors','ook_bits', ...
    'ldpc_errors','info_bits','bad_codewords','codewords','lit_below_power','mean_lit_power_w'});
end

function T=events(d,cfg,err,p,state,limited,seed,cohort,rad)
cuts=[cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
stop=[cuts(2,1)-1;d.frame0(end)];
rows=cell(2,1);
for j=1:2
    dark=find(d.frame0>=cuts(j,1) & d.frame0<=cuts(j,2));
    first=cuts(j,2)+1;
    after=find(d.frame0>=first & d.frame0<=stop(j));
    positions=err(after)<=cfg.reacquire_tolerance_camera_px*d.camera_pitch_m;
    goodPower=p(after)>=d.threshold_w;
    reacquire=find(state(after)=="reacquire",1);
    firstReacquire=NaN;
    if ~isempty(reacquire), firstReacquire=d.frame0(after(reacquire))-first; end
    st=state(dark+1);
    rows{j}=table(seed,cohort,rad,j,first,recovery(positions,cfg),recovery(goodPower,cfg), ...
        firstReacquire,nnz(ismember(st,["acquire","update","reacquire"])),nnz(limited(after)), ...
        'VariableNames',{'wave_seed','cohort','centroid_radius_px','event','return_frame0', ...
        'geometry_recovery_frames','power_recovery_frames','first_reacquire_frames','dark_false_lock','limited_after_return'});
end
T=vertcat(rows{:});
end

function lag=recovery(good,cfg)
idx=find(conv(double(good(:)),ones(cfg.reacquire_dwell_frames,1),'valid')==cfg.reacquire_dwell_frames,1);
lag=NaN;
if ~isempty(idx), lag=idx-1; end
end

function out=analyze_first_return(d,improved,root)
x=d.camera_axis_m;
i=find(d.frame0==51);
frame=double(d.camera_e(:,:,i));
res=frame-median(frame(:));
sigma=max(1.4826*median(abs(res(:))),eps(max(1,max(abs(frame(:))))));
kernel=exp(-0.5*((-9:9)/3).^2);
kernel=kernel/sum(kernel);
noise=sqrt(conv2(kernel(:).^2,kernel.^2,ones(size(frame)),'same'));
score=conv2(kernel(:),kernel,res,'same')./(sigma*noise);
[~,peak]=max(score(:));
[y,col]=ind2sub(size(frame),peak);
[xGrid,yGrid]=meshgrid(x,x);
spot=d.maps_w(:,:,i);
p=spot(1:2:end,1:2:end)+spot(2:2:end,1:2:end)+spot(1:2:end,2:2:end)+spot(2:2:end,2:2:end);
center=[x(col),x(y)];
rows=cell(2,1);
radii=[8;16];
for k=1:2
    use=hypot(xGrid-center(1),yGrid-center(2))<=radii(k)*d.camera_pitch_m+eps;
    sub=p.*use;
    mass=sum(sub,'all');
    xx=sum(sub.*xGrid,'all')/mass;
    yy=sum(sub.*yGrid,'all')/mass;
    rows{k}=table(radii(k),center(1),center(2),mass/sum(p,'all'),xx,yy,d.truth(i,1),d.truth(i,2), ...
        'VariableNames',{'centroid_radius_px','peak_x_m','peak_y_m','fraction_noiseless_power_in_disk', ...
        'noiseless_local_x_m','noiseless_local_y_m','global_truth_x_m','global_truth_y_m'});
end
writetable(vertcat(rows{:}),fullfile(root,'原失败样本首帧局部功率.csv'),'Encoding','UTF-8');
out=struct('x',x,'score',score,'power',p,'peak',center,'truth',d.truth(i,:), ...
    'old',d.filtered(i,:),'new',improved(i,:),'pitch_m',d.camera_pitch_m);
end

function draw_figures(T,d,root,cfg)
f=figure('Visible','off','Position',[30 30 1200 650]);
cleanup=onCleanup(@()close(f));
set(f,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
L=tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
title(L,'种子 646120 · 首次回光帧');
x=d.x*1e3;
values={d.power/max(d.power,[],'all'),d.score};
titles={'无噪光强（峰值归一化）','相机滤波峰值分数'};
angle=linspace(0,2*pi,150);
for k=1:2
    ax=nexttile(L);
    imagesc(ax,x,x,values{k});
    axis(ax,'xy','equal');
    xlim(ax,[-1 6]); ylim(ax,[-5 2]);
    colormap(ax,parula); colorbar(ax);
    hold(ax,'on');
    plot(ax,d.truth(1)*1e3,d.truth(2)*1e3,'w+','MarkerSize',10,'LineWidth',1.8,'DisplayName','无噪光心');
    plot(ax,d.old(1)*1e3,d.old(2)*1e3,'rx','MarkerSize',10,'LineWidth',1.8,'DisplayName','8 像素估计');
    plot(ax,d.new(1)*1e3,d.new(2)*1e3,'mo','MarkerSize',8,'LineWidth',1.8,'DisplayName','16 像素估计');
    for rad=[8 16]
        plot(ax,(d.peak(1)+rad*d.pitch_m*cos(angle))*1e3, ...
            (d.peak(2)+rad*d.pitch_m*sin(angle))*1e3,'w:','HandleVisibility','off');
    end
    title(ax,titles{k}); xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    if k==1, legend(ax,'Location','southwest'); end
end
exportgraphics(f,fullfile(root,'原失败帧局部质心诊断.png'),'Resolution',135);
g=figure('Visible','off','Position',[30 30 1200 700]);
cleanup2=onCleanup(@()close(g));
set(g,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
L=tiledlayout(g,2,2,'TileSpacing','compact','Padding','compact');
title(L,'长失光后指向误差');
for seed=[cfg.development_wave_seed;cfg.wave_seeds].'
    ax=nexttile(L);
    V=T(T.wave_seed==seed & T.scenario=="stress" & T.frame0>=51,:);
    t=(V.frame0-51)*1000/cfg.fps;
    plot(ax,t,V.r8_position_error_m*1e3,'Color',[.74 .30 .25],'LineWidth',1.4,'DisplayName','8 像素');
    hold(ax,'on'); grid(ax,'on');
    plot(ax,t,V.r16_position_error_m*1e3,'Color',[.08 .48 .40],'LineWidth',1.4,'DisplayName','16 像素');
    yline(ax,cfg.reacquire_tolerance_camera_px*d.pitch_m*1e3,'k--','HandleVisibility','off');
    title(ax,sprintf('%d',seed)); xlabel(ax,'回光后时间 (ms)'); ylabel(ax,'指向误差 (mm)');
    if seed==cfg.development_wave_seed, legend(ax,'Location','northeast'); end
end
exportgraphics(g,fullfile(root,'独立重捕定位对照.png'),'Resolution',135);
end
