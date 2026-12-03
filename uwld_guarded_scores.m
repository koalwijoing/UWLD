function z = uwld_guarded_scores(r,seedIndex,d,guardCommands_m,lossThresholdPx)
% Compare causal aperture commands against the same native optical fields.
% Camera pixels refer to d.camera_axis_m. Frame numbers in exported tables start at 1.
arguments
    r (1,1) struct
    seedIndex (1,1) double {mustBeInteger,mustBePositive}
    d (1,1) struct
    guardCommands_m (:,2) double {mustBeReal}
    lossThresholdPx (1,1) double {mustBeFinite,mustBePositive} = 5
end
t = d.time_s(:);
F = numel(t);
assert(F>=3 && size(guardCommands_m,1)==F && isequal(d.frame0(:),(0:F-1).') ...
    && isequal(t,r.time_s(:)) && all(abs(diff(t)*d.fps-1)<1e-6) ...
    && r.wave_seeds(seedIndex)==d.seed,'评分序列的种子、指令、时间轴或采样率不匹配。');
assert(isequal(string(d.methods(:)),["fixed";"previous";"velocity"]), ...
    '基线回放应依次为固定、上一帧保持、匀速预测。');
assert(all(isfinite(d.truth_xy_m),'all'),'缺少可用于逐帧指向评分的无噪质心。');
methods = ["fixed","previous","velocity","guarded"];
M = numel(methods);
radii = d.radii_m(:);
pitch = mean(diff(d.camera_axis_m));
assert(pitch>0 && all(isfinite(diff(d.camera_axis_m))) ...
    && max(abs(diff(d.camera_axis_m)-pitch))<1e-9*pitch,'相机网格须为等距递增坐标。');
cmd = cat(3,d.command_xy_m,guardCommands_m);
delta = cmd-d.truth_xy_m;
errorPx = reshape(hypot(delta(:,1,:),delta(:,2,:)),F,M)/pitch;
finiteCmd = reshape(all(isfinite(cmd),2),F,M);
errorPx(~finiteCmd) = NaN;
frame = (1:F).';
eligible = frame>=3;
x = reshape(r.x_m,1,[]);
edges = reshape(r.edges_m,1,[]);
dx = mean(diff(x));
ball = r.waves{seedIndex}.ballistic_map_w;
guardPower = NaN(F,numel(radii));
for f=1:F
    halo = uwld_halo_frame(r,seedIndex,f);
    field = ball(:,:,f);
    for a=1:numel(radii)
        disk = uwld_disk_cells(x,edges,dx,radii(a),guardCommands_m(f,:));
        if isempty(disk.index), continue; end
        guardPower(f,a) = sum(disk.weight.*field(disk.index))+sum(disk.weight.*halo(disk.index));
    end
end
blocks = cell(M,numel(radii));
summaries = cell(size(blocks));
episodes = cell(size(blocks));
for a=1:numel(radii)
    P = [d.power_w(:,:,a) guardPower(:,a)];
    assert(all(P(isfinite(P))>=0),'收到非法负功率。');
    finitePower = isfinite(P);
    inBounds = finiteCmd & finitePower;
    valid = eligible & inBounds;
    common = all(valid,2);
    lost = eligible & (~inBounds | errorPx>lossThresholdPx);
    errBits = nan(F,M);
    % Group identical validity masks; archived OOK uses a deterministic bit/noise stream per frame.
    [masks,~,groups] = unique(valid.','rows');
    for g=1:size(masks,1)
        active = masks(g,:).';
        if ~any(active), continue; end
        cols = find(groups==g);
        o = uwld_replay_ook(P(:,cols),d.frame0,d.seed,active,d.fps,d.input_w);
        errBits(:,cols) = o.errors;
    end
    nPayload = floor(1e6/d.fps)-128; % same fixed-rate NRZ, 128 pilot bits as uwld_replay_ook
    if any(valid,'all'), assert(nPayload==o.payload_bits); end
    for m=1:M
        keep = valid(:,m);
        missingCmd = eligible & ~finiteCmd(:,m);
        outside = eligible & finiteCmd(:,m) & ~inBounds(:,m);
        loss = lost(:,m);
        key = table(double(d.seed),double(d.level),string(d.dose),methods(m),radii(a), ...
            'VariableNames',{'seed','level','dose','method','radius_m'});
        reason = repmat("valid",F,1);
        reason(loss & keep) = "pointing_error";
        reason(outside) = "aperture_outside_window";
        reason(missingCmd) = "no_finite_command";
        reason(~eligible) = "warmup";
        Q = table(frame,t,eligible,d.truth_xy_m(:,1),d.truth_xy_m(:,2),cmd(:,1,m),cmd(:,2,m), ...
            errorPx(:,m),finiteCmd(:,m),inBounds(:,m),outside,missingCmd,loss,reason,keep,common,P(:,m), ...
            errBits(:,m),nPayload*double(keep),errBits(:,m)/nPayload,'VariableNames', ...
            {'frame','time_s','eligible','truth_x_m','truth_y_m','command_x_m','command_y_m', ...
             'pointing_error_px','command_finite','aperture_in_window','outside_window','missing_command', ...
             'lost','status','ber_included','common','power_w','errors','payload_bits','ber'});
        blocks{m,a} = [repmat(key,F,1),Q];
        starts = find(diff([false;loss])==1);
        ends = find(diff([loss;false])==-1);
        len = ends-starts+1;
        recovered = ends<F;
        leftCensored = starts==3;
        recoveryFrame = nan(size(starts));
        recoveryFrame(recovered) = ends(recovered)+1;
        recoveryTime = nan(size(starts));
        recoveryTime(recovered) = t(recoveryFrame(recovered))-t(starts(recovered));
        event = table(starts,ends,len,leftCensored,~recovered,recoveryFrame,recoveryTime,...
            'VariableNames',{'start_frame','end_frame','lost_frames','left_censored',...
            'right_censored','recovered_at_frame','observed_to_recovery_s'});
        episodes{m,a} = [repmat(key,height(event),1),event];
        ownCount = nnz(keep)*nPayload;
        commonCount = nnz(common)*nPayload;
        ownErrors = sum(errBits(keep,m));
        commonErrors = sum(errBits(common,m));
        e = errorPx(eligible & finiteCmd(:,m),m);
        q95 = NaN;
        if ~isempty(e), q95=prctile(e,95); end
        stats = struct('frames',F,'eligible_frames',nnz(eligible),'finite_command_frames',numel(e), ...
            'outside_frames',nnz(outside),'missing_command_frames',nnz(missingCmd),'lost_frames',nnz(loss), ...
            'lost_fraction',nnz(loss)/nnz(eligible),'episodes',numel(starts),'longest_loss_frames',max([0;len]),...
            'recovered_episodes',nnz(recovered),'right_censored_episodes',nnz(~recovered),...
            'mean_recovery_s',mean(recoveryTime(recovered & ~leftCensored)), ...
            'p95_pointing_error_px',q95,'rms_pointing_error_px',sqrt(mean(e.^2)), ...
            'own_frames',nnz(keep),'own_mean_power_w',mean(P(keep,m)),'own_bits',ownCount,...
            'own_errors',ownErrors,'own_ber',ownErrors/ownCount, ...
            'common_frames',nnz(common),'common_mean_power_w',mean(P(common,m)),...
            'common_bits',commonCount,'common_errors',commonErrors,'common_ber',commonErrors/commonCount);
        summaries{m,a} = [key,struct2table(stats)];
    end
end
z = struct('rows',vertcat(blocks{:}),'summary',vertcat(summaries{:}),'events',vertcat(episodes{:}), ...
    'camera_pitch_m',pitch,'loss_threshold_px',lossThresholdPx,'warmup_frames',2);
end
