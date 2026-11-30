function run_reacquisition()
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'frozen'),'-begin');
cfg = jsondecode(fileread(fullfile(root,'协议.json')));
source = strtrim(fileread(fullfile(root,'frozen','案例路径_10m.txt')));
stored = load(fullfile(source,'仿真结果.mat'),'runs');
if iscell(stored.runs), r = stored.runs{1}; else, r = stored.runs; end
scatter = r.scattering.map_w;
detector = uwld_receiver_settings(r.parameters);
detector.decision_noise_rms_a = cfg.noise_uA*1e-6;
threshold_w = 2*sqrt(2)*detector.decision_noise_rms_a*erfcinv(2*cfg.power_threshold_ideal_ook_ber) ...
    /(detector.responsivity_a_w*detector.coupling);
waveSeeds = cfg.wave_seeds(:);
assert(isempty(intersect(waveSeeds,r.wave_seeds)) && cfg.fps==r.parameters.fps);
reference = struct('x_m',r.x_m,'edge_m',r.edges_m,'time_s',r.time_s, ...
    'ballistic_w',r.waves{1}.ballistic_map_w, ...
    'meta',struct('seed',r.wave_seeds(1),'parameters',r.parameters));
old = readtable(fullfile(root,'frozen','旧跟踪回归.csv'),'Encoding','UTF-8');
old = old(old.seed==reference.meta.seed,:);
replayed = observe_and_track(reference,scatter,cfg,false,threshold_w);
assert(isequaln(isfinite(replayed.power_w(:,3,1)),logical(old.velocity_r1_inside)));
assert(max(abs(replayed.command(:,1,4)-old.guarded_x_m))<1e-12);
assert(max(abs(replayed.power_w(:,4,1)-old.guarded_r1_w))<1e-15);
clear reference replayed old
fprintf('REFERENCE_TRACK_PASS\n');
methods = ["fixed" "previous" "velocity" "filtered_guarded"];
n = numel(waveSeeds);
records = cell(n,2);
tracking = cell(n,2);
events = cell(n,1);
comm = cell(n,1);
limits = cell(n,1);
for k = 1:n
    seed = waveSeeds(k);
    v = load(fullfile(root,sprintf('波动_%d.mat',seed)));
    assert(v.meta.seed==seed && numel(v.time_s)==cfg.frames && ...
        max(abs(v.x_m-r.x_m))<1e-15 && max(abs(v.edge_m-r.edges_m))<1e-15);
    base = observe_and_track(v,scatter,cfg,false,threshold_w);
    stress = observe_and_track(v,scatter,cfg,true,threshold_w);
    assert(isequaln(base.camera_e(:,:,1:24),stress.camera_e(:,:,1:24)));
    assert(isequaln(base.command(1:25,:,:),stress.command(1:25,:,:)));
    firstReturn = cfg.long_loss_frame0_inclusive(2)+2;
    assert(max(stress.translation_loss(firstReturn:end))<1e-3,'Shift exceeded the available optical window.');
    [records{k,1},tracking{k,1}] = tracking_tables(base,seed,"natural",methods);
    [records{k,2},tracking{k,2}] = tracking_tables(stress,seed,"stress",methods);
    events{k} = score_events(stress,seed,cfg,methods);
    P = cat(2,base.power_w(:,[1 4],1),stress.power_w(:,[1 4],1));
    mask = base.eligible;
    assert(all(isfinite(P(mask,:)),'all'));
    o = uwld_replay_ook(P,base.frame0,seed,mask,cfg.fps,r.parameters.input_w,detector);
    l = uwld_replay_ook_ldpc(P,base.frame0,seed,mask,cfg.fps,r.parameters.input_w,cfg.code_rate,detector);
    scenario = ["natural";"natural";"stress";"stress"];
    m = ["fixed";"filtered_guarded";"fixed";"filtered_guarded"];
    comm{k} = table(repmat(seed,4,1),scenario,m,repmat(nnz(mask),4,1), ...
        o.total_errors(:),repmat(o.total_payload_bits,4,1),l.total_errors_uncoded(:), ...
        repmat(l.config.coded_bits,4,1),l.total_errors_ldpc(:),repmat(l.config.info_bits,4,1), ...
        l.codeword_failures(:),repmat(l.config.codewords,4,1), ...
        'VariableNames',{'wave_seed','scenario','method','frames','ook_errors','ook_bits', ...
        'pre_ldpc_errors','coded_bits','ldpc_errors','info_bits','bad_codewords','codewords'});
    limits{k} = table(seed,v.meta.power_error,max(stress.translation_loss),threshold_w, ...
        'VariableNames',{'wave_seed','max_fft_power_error_rel','max_translation_clip_rel','power_threshold_w'});
    fprintf('SEED_PASS %d common natural/stress frames %d/%d\n',seed,nnz(base.common),nnz(stress.common));
    % Each seed becomes readable as soon as it is completed.
    writetable(events{k},fullfile(root,sprintf('重捕_%d.csv',seed)),'Encoding','UTF-8');
end
F = vertcat(records{:});
T = vertcat(tracking{:});
E = vertcat(events{:});
C = vertcat(comm{:});
writetable(F,fullfile(root,'逐帧光心指令与功率.csv'),'Encoding','UTF-8');
writetable(T,fullfile(root,'跟踪逐种子.csv'),'Encoding','UTF-8');
writetable(E,fullfile(root,'失光重捕事件.csv'),'Encoding','UTF-8');
writetable(C,fullfile(root,'通信逐种子.csv'),'Encoding','UTF-8');
writetable(vertcat(limits{:}),fullfile(root,'功率与边界核对.csv'),'Encoding','UTF-8');
[G,S] = findgroups(C(:,{'scenario','method'}));
for name = ["frames","ook_errors","ook_bits","pre_ldpc_errors","coded_bits","ldpc_errors","info_bits","bad_codewords","codewords"]
    S.(name) = splitapply(@sum,C.(name),G);
end
S.ook_ber = S.ook_errors./S.ook_bits;
S.ldpc_ber = S.ldpc_errors./S.info_bits;
writetable(S,fullfile(root,'通信汇总.csv'),'Encoding','UTF-8');
fprintf('REACQUISITION_NUMERIC_PASS\n');
draw_results(F,cfg,root,threshold_w);
fprintf('REACQUISITION_FIGURE_SAVED\n');
end

function d = observe_and_track(v,scatter,cfg,stress,threshold_w)
x = v.x_m;
edges = v.edge_m;
nt = numel(v.time_s);
frame0 = (0:nt-1).';
radii = cfg.radii_mm*1e-3;
pitch = mean(diff(x));
xc = (x(1:2:end)+x(2:2:end))/2;
camera = struct('dose',cfg.camera_dose,'seed',v.meta.seed, ...
    'level',v.meta.parameters.subharmonic_levels,'noise_enabled',true);
observed = zeros(numel(xc),numel(xc),nt,'single');
measured = NaN(nt,2);
truth = NaN(nt,2);
baseline = zeros(nt,2,3);
maps = v.ballistic_w+scatter;
isDark = false(nt,1);
shiftClip = zeros(nt,1);
if stress
    cuts = [cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
    for k=1:size(cuts,1)
        isDark = isDark | (frame0>=cuts(k,1) & frame0<=cuts(k,2));
    end
    for k = find(frame0>cfg.long_loss_frame0_inclusive(2)).'
        raw = v.ballistic_w(:,:,k);
        shifted = translate(raw,cfg.post_long_return_shift_native_pixels_xy);
        maps(:,:,k) = shifted+scatter;
        shiftClip(k) = max(0,1-sum(shifted,'all')/sum(raw,'all'));
    end
    maps(:,:,isDark) = 0;
end
for k = 1:nt
    if k>1
        baseline(k,:,2) = baseline(k-1,:,2);
        if all(isfinite(measured(k-1,:))), baseline(k,:,2)=measured(k-1,:); end
        baseline(k,:,3) = baseline(k,:,2);
        if k>2 && all(isfinite(measured(k-2:k-1,:)),'all')
            dxy = measured(k-1,:)-measured(k-2,:);
            dt = v.time_s(k)-v.time_s(k-1);
            baseline(k,:,3) = measured(k-1,:)+dxy*(dt/(v.time_s(k-1)-v.time_s(k-2)));
        end
    end
    spot = maps(:,:,k);
    total = sum(spot,'all');
    if total>0
        truth(k,:) = [sum(spot,1)*x.',sum(spot,2).'*x.']/total;
    end
    half = spot(1:2:end,1:2:end)+spot(2:2:end,1:2:end)+spot(1:2:end,2:2:end)+spot(2:2:end,2:2:end);
    obs = uwld_localize(half,xc,camera,k);
    observed(:,:,k) = single(obs.image_e);
    measured(k,:) = obs.estimates_m(2,:);
end
[guarded,state,limited,score,filtered] = uwld_test_guarded_control(observed,xc,v.time_s,edges,max(radii));
assert(all(vecnorm(diff(guarded),2,2)<=0.025*diff(v.time_s)+1e-12));
prefix = uwld_test_guarded_control(observed(:,:,1:52),xc,v.time_s(1:52),edges,max(radii));
assert(isequal(guarded(1:52,:),prefix));
command = cat(3,baseline,guarded);
power = NaN(nt,4,numel(radii));
for a=1:numel(radii)
    for k=1:nt
        spot = maps(:,:,k);
        for m=1:4
            ap = uwld_disk_cells(x,edges,pitch,radii(a),command(k,:,m));
            if ~isempty(ap.index)
                power(k,m,a) = sum(ap.weight.*spot(ap.index));
            end
        end
    end
end
assert(all(power(isDark,[1 4],:)==0,'all'));
eligible = frame0>=cfg.startup_frames;
common = eligible & all(isfinite(power),[2 3]);
d = struct('camera_e',observed,'truth',truth,'estimate',measured,'filtered',filtered, ...
    'score',score,'state',state,'limited',limited,'command',command,'power_w',power, ...
    'frame0',frame0,'time_s',v.time_s(:),'camera_pitch_m',mean(diff(xc)), ...
    'threshold_w',threshold_w,'dark',isDark,'translation_loss',shiftClip, ...
    'radii_mm',cfg.radii_mm,'eligible',eligible,'common',common);
end

function out = translate(img,xy)
n = size(img,1);
cols = max(1,1-xy(1)):min(n,n-xy(1));
rows = max(1,1-xy(2)):min(n,n-xy(2));
out = zeros(size(img));
out(rows+xy(2),cols+xy(1)) = img(rows,cols);
end

function [F,T] = tracking_tables(d,seed,scenario,methods)
n = numel(d.frame0);
F = table(repmat(seed,n,1),repmat(scenario,n,1),d.frame0,d.time_s,d.eligible,d.dark,d.common, ...
    d.truth(:,1),d.truth(:,2),d.estimate(:,1),d.estimate(:,2),d.filtered(:,1),d.filtered(:,2), ...
    d.score,d.state,d.limited, ...
    'VariableNames',{'wave_seed','scenario','frame0','time_s','eligible','dark','common','truth_x_m', ...
    'truth_y_m','camera_x_m','camera_y_m','filtered_x_m','filtered_y_m','guarded_score','guarded_command_state','limited'});
rows = cell(numel(methods),numel(d.radii_mm));
for m=1:numel(methods)
    name = methods(m);
    xy = d.command(:,:,m);
    err = vecnorm(xy-d.truth,2,2);
    F.(name+"_x_m")=xy(:,1);
    F.(name+"_y_m")=xy(:,2);
    F.(name+"_pointing_error_m")=err;
    for a=1:numel(d.radii_mm)
        p = d.power_w(:,m,a);
        seen = d.eligible & isfinite(p);
        lit = d.eligible & ~d.dark;
        F.(name+"_r"+a+"_w")=p;
        rows{m,a} = table(seed,scenario,name,d.radii_mm(a),nnz(d.eligible),nnz(seen), ...
            nnz(d.eligible & ~isfinite(p)),sqrt(mean(err(lit).^2)), ...
            nnz(lit & isfinite(p) & p<d.threshold_w),nnz(lit & ~isfinite(p)),nnz(lit),mean(p(lit & isfinite(p))), ...
            'VariableNames',{'wave_seed','scenario','method','radius_mm','eligible','valid','outside', ...
            'lit_pointing_rms_m','lit_known_low','lit_unknown','lit_frames','lit_mean_w'});
    end
end
T = vertcat(rows{:});
end

function T = score_events(d,seed,cfg,methods)
cuts = [cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
stop = [cuts(2,1)-1;d.frame0(end)];
blocks = cell(size(cuts,1),numel(methods));
for e=1:size(cuts,1)
    loss = d.frame0>=cuts(e,1) & d.frame0<=cuts(e,2);
    % Controller states on the next frame reflect decisions on the loss frame.
    obsState = d.state(find(loss)+1);
    return0 = cuts(e,2)+1;
    tail = find(d.frame0>=return0 & d.frame0<=stop(e));
    reacquire = find(d.state(tail)=="reacquire",1);
    stateLag = NaN;
    if ~isempty(reacquire), stateLag = d.frame0(tail(reacquire))-return0; end
    for m=1:numel(methods)
        err = vecnorm(d.command(tail,:,m)-d.truth(tail,:),2,2);
        geo = err<=cfg.reacquire_tolerance_camera_px*d.camera_pitch_m;
        power = d.power_w(tail,m,1)>=d.threshold_w;
        holds = NaN; searches = NaN; falseLock = NaN; limitCount = NaN; declareLag = NaN;
        if m==numel(methods)
            holds = nnz(obsState=="hold"); searches = nnz(obsState=="search");
            falseLock = nnz(ismember(obsState,["update","acquire","reacquire"]));
            limitCount = nnz(d.limited(tail)); declareLag = stateLag;
        end
        blocks{e,m} = table(seed,e,methods(m),cuts(e,1),cuts(e,2),return0, ...
            latency(geo,cfg.reacquire_dwell_frames),latency(power,cfg.reacquire_dwell_frames), ...
            holds,searches,falseLock,limitCount,declareLag,numel(tail), ...
            'VariableNames',{'wave_seed','event','method','first_dark_frame0','last_dark_frame0','return_frame0', ...
            'geometry_recovery_frames','power_recovery_frames','hold_observation_count','search_observation_count', ...
            'false_lock_observation_count','post_return_limited_count','controller_reacquire_lag','available_post_frames'});
    end
end
T = vertcat(blocks{:});
end

function lag = latency(good,dwell)
idx = find(conv(double(good(:)),ones(dwell,1),'valid')==dwell,1);
lag = NaN;
if ~isempty(idx), lag=idx-1; end
end

function draw_results(F,cfg,root,threshold_w)
f = figure('Visible','off','Position',[30 30 1250 850]);
closer = onCleanup(@()close(f));
set(f,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
L = tiledlayout(f,3,2,'Padding','compact','TileSpacing','compact');
title(L,'10 m 受控失光与重捕 · 3 mm 圆孔');
cuts = [cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
for s=cfg.wave_seeds(:).'
    q=F(F.wave_seed==s & F.scenario=="stress",:);
    ax=nexttile(L);
    hold(ax,'on'); grid(ax,'on');
    for e=1:2, xregion(ax,cuts(e,1)/cfg.fps,(cuts(e,2)+1)/cfg.fps,'FaceColor',[.7 .7 .7],'FaceAlpha',0.27,'HandleVisibility','off'); end
    plot(ax,q.time_s,1e3*q.truth_x_m,'k-','DisplayName','无噪光心');
    plot(ax,q.time_s,1e3*q.camera_x_m,'Color',[.65 .65 .65],'DisplayName','原始相机估计');
    plot(ax,q.time_s,1e3*q.filtered_guarded_x_m,'Color',[.03 .45 .39],'LineWidth',1.7,'DisplayName','滤波保护指令');
    title(ax,sprintf('种子 %d · x 位置',s)); ylabel(ax,'位置 (mm)'); xlabel(ax,'时间 (s)');
    if s==cfg.wave_seeds(1), legend(ax,'Location','northwest'); end
    ax=nexttile(L);
    hold(ax,'on'); grid(ax,'on');
    for e=1:2, xregion(ax,cuts(e,1)/cfg.fps,(cuts(e,2)+1)/cfg.fps,'FaceColor',[.7 .7 .7],'FaceAlpha',0.27,'HandleVisibility','off'); end
    plot(ax,q.time_s,1e6*q.fixed_r1_w,'Color',[.25 .38 .65],'DisplayName','固定光轴');
    plot(ax,q.time_s,1e6*q.filtered_guarded_r1_w,'Color',[.03 .45 .39],'LineWidth',1.7,'DisplayName','滤波保护');
    yline(ax,1e6*threshold_w,'k--',sprintf('%.3f µW',threshold_w*1e6), ...
        'HandleVisibility','off','LabelHorizontalAlignment','left');
    title(ax,sprintf('种子 %d · 接收功率',s)); ylabel(ax,'功率 (µW)'); xlabel(ax,'时间 (s)');
    if s==cfg.wave_seeds(1), legend(ax,'Location','southwest'); end
end
exportgraphics(f,fullfile(root,'失光与重捕时序.png'),'Resolution',135);
end
