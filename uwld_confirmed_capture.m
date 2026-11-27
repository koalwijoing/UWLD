function g = uwld_confirmed_capture(camera_e,axis_m,time_s,ratio,threshold)
% 比较多帧峰值在前后两段的强度，一帧以后才发出依赖它的指令。
arguments
    camera_e {mustBeNumeric,mustBeReal,mustBeFinite}
    axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    time_s {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    ratio (1,1) double {mustBeMember(ratio,[0 .35 .50])}
    threshold (1,1) double {mustBeFinite,mustBeGreaterThan(threshold,1)}
end
t = double(time_s(:));
F = size(camera_e,3);
assert(numel(t)==F && all(diff(t)>0));
e = uwld_confirmation_evidence(camera_e,axis_m);
scores = uwld_confirmation_scores(e,ratio);
[hasSearch,windowIndex] = max(scores>=threshold,[],2);
commands = zeros(F,2);
measurements = nan(F,2);
estimates = nan(F,2);
usedWindow = nan(F,1);
confidence = max(scores,[],2,'omitnan');
usedHalfScores = nan(F,2);
state = strings(F,1);
accepted = [NaN NaN];
pending = [NaN NaN];
miss = 0;
for f=1:F
    if all(isfinite(accepted)), commands(f,:) = accepted; end
    single = e.xy_m(f,:,1);
    jump = 2*e.pitch_m + 0.025*(t(f)-t(max(f-1,1)));
    if hasSearch(f)
        h = windowIndex(f);
        measurements(f,:) = e.xy_m(f,:,h);
        usedWindow(f) = e.windows(h);
        confidence(f) = scores(f,h);
        usedHalfScores(f,:) = [e.first_half_z(f,h),e.last_half_z(f,h)];
    end
    if ~all(isfinite(accepted)) && hasSearch(f)
        state(f) = "acquire";
    elseif e.peaks(f,1)>=5.5 && miss<=2 && norm(single-accepted)<=jump
        measurements(f,:) = single;
        usedWindow(f) = 1;
        confidence(f) = e.peaks(f,1);
        usedHalfScores(f,:) = NaN;
        state(f) = "update";
    elseif hasSearch(f) && all(isfinite(pending)) && norm(measurements(f,:)-pending)<=jump
        state(f) = "reacquire";
    else
        miss = miss+1;
        pending = measurements(f,:);
        state(f) = "search";
        if all(isfinite(accepted)) && miss<=2, state(f)="hold"; end
        estimates(f,:) = accepted;
        continue;
    end
    accepted = measurements(f,:);
    estimates(f,:) = accepted;
    miss = 0;
    pending = [NaN NaN];
end
g = struct('commands_m',commands,'measurements_m',measurements,'estimates_m',estimates, ...
    'status',state,'confidence_z',confidence,'declared',ismember(state,["acquire","reacquire"]), ...
    'first_lock',state=="acquire",'evidence_window',usedWindow,'single_peak_z',e.peaks(:,1), ...
    'search_peak_z',max(scores,[],2,'omitnan'),'selected_half_scores_z',usedHalfScores, ...
    'config',struct('windows',e.windows,'threshold',threshold,'tracking_threshold',5.5, ...
    'minimum_half_to_full_ratio',ratio,'sigma_px',3,'centroid_radius_px',8, ...
    'gate_base_px',2,'speed_m_s',0.025,'max_hold_frames',2,'reacquire_confirmations',2, ...
    'initial_command_m',[0 0],'pixel_pitch_m',e.pitch_m,'command_delay_frames',1));
end
