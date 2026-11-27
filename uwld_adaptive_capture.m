function g = uwld_adaptive_capture(camera_e,axis_m,time_s,windows,threshold)
% 搜索时采用首先越过门限的最短窗口。正常跟踪使用既有单帧控制规则。
arguments
    camera_e {mustBeNumeric,mustBeReal,mustBeFinite}
    axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    time_s {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    windows (1,:) double {mustBeMember(windows,[1 4 8])}
    threshold (1,1) double {mustBeFinite,mustBeGreaterThan(threshold,1)}
end
t = double(time_s(:));
F = size(camera_e,3);
assert(numel(t)==F && all(diff(t)>0) && ~isempty(windows) && all(diff(windows)>0));
e = uwld_adaptive_evidence(camera_e,axis_m,unique([1,windows]));
available = e.peaks(:,ismember(e.windows,windows))>=threshold;
[hasSearch,firstAvailable] = max(available,[],2);
columns = find(ismember(e.windows,windows));
commands = zeros(F,2);
measurements = nan(F,2);
estimates = nan(F,2);
usedWindow = nan(F,1);
confidence = nan(F,1);
state = strings(F,1);
accepted = [NaN NaN];
pending = [NaN NaN];
miss = 0;
for f=1:F
    if all(isfinite(accepted)), commands(f,:) = accepted; end
    single = e.xy_m(f,:,1);
    jump = 2*e.pitch_m + 0.025*(t(f)-t(max(f-1,1)));
    if hasSearch(f)
        h = columns(firstAvailable(f));   % 使用已经满足门限的最短观测窗口
        measurements(f,:) = e.xy_m(f,:,h);
        usedWindow(f) = e.windows(h);
        confidence(f) = e.peaks(f,h);
    else
        confidence(f) = max(e.peaks(f,columns),[],'omitnan');
    end
    if ~all(isfinite(accepted)) && hasSearch(f)
        state(f) = "acquire";
    elseif e.peaks(f,1)>=5.5 && miss<=2 && norm(single-accepted)<=jump
        measurements(f,:) = single;
        usedWindow(f) = 1;
        confidence(f) = e.peaks(f,1);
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
    'search_peak_z',max(e.peaks(:,columns),[],2,'omitnan'), ...
    'config',struct('windows',windows,'threshold',threshold,'tracking_threshold',5.5, ...
    'sigma_px',3,'centroid_radius_px',8,'gate_base_px',2,'speed_m_s',0.025,'max_hold_frames',2, ...
    'reacquire_confirmations',2,'initial_command_m',[0 0],'pixel_pitch_m',e.pitch_m, ...
    'command_delay_frames',1));
end
