function run_tracking_stability()
% Replay the archived optical fields using identical camera draws.
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'frozen'),'-begin');
cfg = jsondecode(fileread(fullfile(root,'协议.json')));
archive = strtrim(fileread(fullfile(root,'案例路径_10m.txt')));
runs = uwld_load_results(string(archive));
r = runs{1};
assert(isequal(r.wave_seeds(:),cfg.wave_seeds(:)) && r.parameters.distance_m==10);
assert(isequal(r.aperture_radii_m(:)*1e3,cfg.radii_mm(:)));
historical = readtable(fullfile(root,'逐种子双孔径功率与误码.csv'), ...
    'Encoding','UTF-8');
opt = uwld_receiver_settings(r.parameters);
opt.decision_noise_rms_a = cfg.noise_uA*1e-6;
limits = 2*sqrt(2)*opt.decision_noise_rms_a*erfcinv(2*cfg.low_power_ideal_ook_ber) ...
    /(opt.responsivity_a_w*opt.coupling);
seeds = r.wave_seeds(:);
nt = numel(r.time_s);
ns = numel(seeds);
methods = ["fixed" "previous" "velocity" "guarded"];
radii = r.aperture_radii_m;
xy = reshape(r.x_m,1,[]);
dx = mean(diff(xy));
logRows = cell(ns,1);
benchRows = cell(ns,1);
berRows = cell(ns,2);
plotData = cell(ns,1);
for k = 1:ns
    s = uwld_current_replay_data(r,k,string(cfg.camera_dose));
    eligible = s.frame0>=cfg.startup_frames;
    [cmd,status,hitLimit,z,filtered] = controlled(s.camera_e,s.camera_axis_m,s.time_s,r.edges_m,max(radii));
    prefix = controlled(s.camera_e(:,:,1:30),s.camera_axis_m,s.time_s(1:30),r.edges_m,max(radii));
    assert(isequal(cmd(1:30,:),prefix),'Guarded control depends on future imagery.');
    assert(all(vecnorm(diff(cmd),2,2)<=0.025*diff(s.time_s)+1e-12));
    assert(all(cmd-max(radii)>=r.edges_m(1) & cmd+max(radii)<=r.edges_m(end),'all'));
    command = cat(3,s.command_xy_m,cmd);
    power = cat(2,s.power_w,NaN(nt,1,numel(radii)));
    wave = r.waves{k}.ballistic_map_w;
    joint = wave+r.scattering.map_w;
    for a = 1:numel(radii)
        for f = 1:nt
            aperture = uwld_disk_cells(xy,r.edges_m,dx,radii(a),cmd(f,:));
            assert(~isempty(aperture.index));
            image = joint(:,:,f);
            power(f,4,a) = sum(aperture.weight.*image(aperture.index));
        end
    end
    inWindow = isfinite(power);
    assert(all(inWindow(:,4,:),'all'));
    common = eligible & all(inWindow,[2 3]);
    assert(isequal(common,s.included));
    annulus = abs(xy)>=10e-3;
    outer = annulus(:) | annulus(:).';
    flat = reshape(wave,numel(outer),[]);
    edgeShare = (sum(flat(outer(:),:),1)./sum(flat,1)).';
    maxTruth = max(abs(s.truth_xy_m),[],2);
    deltaMeas = vecnorm(s.measured_xy_m-s.truth_xy_m,2,2);
    observedSpeed = [NaN;vecnorm(diff(s.measured_xy_m),2,2)./diff(s.time_s)];
    logRows{k} = table(repmat(seeds(k),nt,1),s.frame0,s.time_s,eligible,common, ...
        s.truth_xy_m(:,1),s.truth_xy_m(:,2),s.measured_xy_m(:,1),s.measured_xy_m(:,2), ...
        deltaMeas,observedSpeed,filtered(:,1),filtered(:,2),z,status,hitLimit,edgeShare, ...
        'VariableNames',{'seed','frame0','time_s','eligible','common','truth_x_m','truth_y_m', ...
        'camera_x_m','camera_y_m','camera_error_m','camera_speed_m_s','guarded_estimate_x_m', ...
        'guarded_estimate_y_m','guarded_score','guarded_command_state','guarded_limited','edge_ballistic_share'});
    stats = cell(numel(methods),numel(radii));
    for m = 1:numel(methods)
        tag = methods(m);
        C = command(:,:,m);
        logRows{k}.(tag+"_x_m") = C(:,1);
        logRows{k}.(tag+"_y_m") = C(:,2);
        err = vecnorm(C-s.truth_xy_m,2,2);
        for a = 1:numel(radii)
            y = power(:,m,a);
            seen = eligible & inWindow(:,m,a);
            outside = eligible & ~inWindow(:,m,a);
            low = sum(y(seen)<limits.',1);
            suffix = "_r"+a;
            logRows{k}.(tag+suffix+"_w") = y;
            logRows{k}.(tag+suffix+"_inside") = inWindow(:,m,a);
            stats{m,a} = table(seeds(k),radii(a)*1e3,tag,nnz(eligible),nnz(seen), ...
                nnz(outside),nnz(outside & maxTruth<=r.edges_m(end)-radii(a)), ...
                mean(y(seen)),mean(y(common)),sqrt(mean(err(eligible).^2)), ...
                low(1),low(2),limits(1),limits(2), ...
                'VariableNames',{'seed','radius_mm','method','eligible','valid','outside', ...
                'outside_with_truth_disk_inside','mean_valid_w','mean_common_w','pointing_rms_all_m', ...
                'known_low_ber01','known_low_ber02','threshold_ber01_w','threshold_ber02_w'});
        end
    end
    benchRows{k} = vertcat(stats{:});
    plotData{k} = struct('replay',s,'command',command,'power',power,'eligible',eligible, ...
        'outside',~inWindow,'status',status);
    berRows{k,1} = communication(s,power,methods,radii,common,opt,"common",cfg.code_rate);
    monitor = berRows{k,1};
    for a = 1:numel(radii)
        old = historical(historical.distance_m==10 & historical.wave_seed==seeds(k) ...
            & historical.noise_uA==cfg.noise_uA & historical.radius_mm==radii(a)*1e3,:);
        v = monitor(monitor.method=="previous" & monitor.radius_mm==radii(a)*1e3,:);
        assert(isequal([v.ook_errors v.pre_ldpc_errors v.ldpc_errors v.failed_codewords], ...
            [old.ook_errors old.pre_ldpc_errors old.ldpc_errors old.failed_codewords]));
    end
    fprintf('seed %d: historical replay matches on %d shared frames\n',seeds(k),nnz(common));
    selected = [1 4];
    assert(all(inWindow(eligible,selected,:),'all'));
    berRows{k,2} = communication(s,power(:,selected,:),methods(selected),radii, ...
        eligible,opt,"all_frames",cfg.code_rate);
    fprintf('seed %d: fixed and guarded replayed on all %d eligible frames\n',seeds(k),nnz(eligible));
end
T = vertcat(logRows{:});
P = vertcat(benchRows{:});
B = vertcat(berRows{:});
Q = summarize(P,B);
writetable(T,fullfile(root,'逐帧光心指令与功率.csv'),'Encoding','UTF-8');
writetable(P,fullfile(root,'逐种子有效率与低功率.csv'),'Encoding','UTF-8');
writetable(B,fullfile(root,'逐种子通信误码.csv'),'Encoding','UTF-8');
writetable(Q,fullfile(root,'跟踪与通信汇总.csv'),'Encoding','UTF-8');
fprintf('TRACKING_NUMERIC_PASS\n');
draw_diagnostics(plotData,root,max(radii));
fprintf('TRACKING_FIGURES_SAVED\n');
end

function [cmd,state,limited,score,estimate] = controlled(camera,axis,time,edges,r)
g = uwld_guarded_tracker(camera,axis,time);
n = numel(time);
cmd = zeros(n,2);
state = repmat("initial",n,1);
limited = false(n,1);
bound = [edges(1)+r,edges(end)-r];
for k = 2:n
    state(k) = g.status(k-1);
    desired = g.commands_m(k,:);
    if state(k)=="hold"
        desired = cmd(k-1,:);
    elseif state(k)=="search" || ~all(isfinite(g.estimates_m(k-1,:)))
        desired = [0 0];
    end
    bounded = min(max(desired,bound(1)),bound(2));
    step = bounded-cmd(k-1,:);
    limit = g.config.max_speed_m_s*(time(k)-time(k-1));
    if norm(step)>limit
        step = step*(limit/norm(step));
        limited(k) = true;
    end
    limited(k) = limited(k) || any(desired~=bounded);
    cmd(k,:) = cmd(k-1,:)+step;
end
score = g.confidence_z;
estimate = g.measurements_m;
end

function T = communication(s,power,methods,radii,mask,opt,cohort,codeRate)
o = uwld_replay_ook(power,s.frame0,s.seed,mask,s.fps,s.input_w,opt);
l = uwld_replay_ook_ldpc(power,s.frame0,s.seed,mask,s.fps,s.input_w,codeRate,opt);
n = numel(methods)*numel(radii);
T = table(repmat(s.seed,n,1),repmat(cohort,n,1),repmat(methods(:),numel(radii),1), ...
    repelem(radii(:)*1e3,numel(methods)),repmat(nnz(mask),n,1),o.total_errors(:), ...
    repmat(o.total_payload_bits,n,1),l.total_errors_uncoded(:),repmat(l.config.coded_bits,n,1), ...
    l.total_errors_ldpc(:),repmat(l.config.info_bits,n,1),l.codeword_failures(:),repmat(l.config.codewords,n,1), ...
    'VariableNames',{'seed','cohort','method','radius_mm','frames','ook_errors','ook_bits', ...
    'pre_ldpc_errors','coded_bits','ldpc_errors','info_bits','failed_codewords','codewords'});
end

function Q = summarize(P,B)
[G,K] = findgroups(B(:,{'cohort','radius_mm','method'}));
out = cell(height(K),1);
for k = 1:height(K)
    t = B(G==k,:);
    p = P(P.radius_mm==K.radius_mm(k) & P.method==K.method(k),:);
    n = sum(p.eligible);
    u = sum(p.outside);
    lo1 = sum(p.known_low_ber01);
    lo2 = sum(p.known_low_ber02);
    row = table(sum(t.frames),sum(p.valid),n,u,sum(p.outside_with_truth_disk_inside), ...
        mean(p.mean_common_w),mean(p.mean_valid_w),lo1/n,(lo1+u)/n,lo2/n,(lo2+u)/n, ...
        sum(t.ook_errors),sum(t.ook_bits),sum(t.ook_errors)/sum(t.ook_bits), ...
        sum(t.pre_ldpc_errors),sum(t.coded_bits),sum(t.pre_ldpc_errors)/sum(t.coded_bits), ...
        sum(t.ldpc_errors),sum(t.info_bits),sum(t.ldpc_errors)/sum(t.info_bits), ...
        sum(t.failed_codewords),sum(t.codewords), ...
        'VariableNames',{'ber_frames','valid','eligible','outside','outside_with_truth_disk_inside', ...
        'mean_common_w','mean_valid_w','low_at_ber01_min','low_at_ber01_max','low_at_ber02_min','low_at_ber02_max', ...
        'ook_errors','ook_bits','ook_ber','pre_ldpc_errors','coded_bits','pre_ldpc_ber','ldpc_errors','info_bits', ...
        'ldpc_ber','failed_codewords','codewords'});
    out{k} = [K(k,:),row];
end
Q = vertcat(out{:});
end

function draw_diagnostics(data,root,r)
f = figure('Visible','off','Position',[10 10 1250 960]);
clean = onCleanup(@() close(f));
set(f,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
l = tiledlayout(f,numel(data),3,'TileSpacing','compact','Padding','compact');
title(l,'10 m 光斑定位、孔径指令与接收功率');
labels = {'无噪光心','相机估计','沿用上一帧','匀速预测','带回退'};
colors = [0 0 0; .63 .64 .66; .17 .41 .70; .82 .27 .16; .11 .53 .42];
styles = {'-','-','--',':','-'};
for k = 1:numel(data)
    d = data{k};
    t = d.replay.time_s;
    for c = 1:2
        ax = nexttile(l);
        hold(ax,'on'); grid(ax,'on');
        A = [d.replay.truth_xy_m(:,c) d.replay.measured_xy_m(:,c) reshape(d.command(:,c,2:4),[],3)]*1e3;
        for j = 1:size(A,2)
            plot(ax,t,A(:,j),styles{j},'Color',colors(j,:),'LineWidth',1.15,'DisplayName',labels{j});
        end
        yline(ax,(d.replay.window_m/2-r)*1e3,'k--','HandleVisibility','off');
        yline(ax,-(d.replay.window_m/2-r)*1e3,'k--','HandleVisibility','off');
        title(ax,sprintf('种子 %d · %s 位置',d.replay.seed,char(119+c)));
        ylabel(ax,'位置 (mm)'); xlabel(ax,'时间 (s)');
        if k==1 && c==1, legend(ax,'Location','best','FontSize',8); end
    end
    ax = nexttile(l);
    hold(ax,'on'); grid(ax,'on');
    selected = [1 2 3 4];
    names = {'固定光轴','沿用上一帧','匀速预测','带回退'};
    rows = find(d.eligible);
    for j = selected
        plot(ax,t(rows),d.power(rows,j,1)*1e6,'LineWidth',1.2,'DisplayName',names{j});
    end
    title(ax,sprintf('种子 %d · 3 mm 圆孔',d.replay.seed));
    ylabel(ax,'接收功率 (µW)'); xlabel(ax,'时间 (s)');
    if k==1, legend(ax,'Location','best','FontSize',8); end
end
exportgraphics(f,fullfile(root,'跟踪位置与功率.png'),'Resolution',135);
end
