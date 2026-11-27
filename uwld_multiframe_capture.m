function g = uwld_multiframe_capture(camera_e,camera_axis_m,time_s,K,threshold)
% 搜索/重捕获用K帧证据。正常跟踪使用相同的单帧5.5门限；指令延迟一帧。
arguments
    camera_e {mustBeNumeric,mustBeReal,mustBeFinite}
    camera_axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    time_s {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    K (1,1) double {mustBeMember(K,[1 2 4])}
    threshold (1,1) double {mustBeFinite,mustBeGreaterThan(threshold,1)}
end
t = double(time_s(:));
F = size(camera_e,3);
assert(numel(t)==F && all(diff(t)>0),'时间轴须与相机帧一致。');
pitch = mean(diff(double(camera_axis_m(:))));
windows = unique([1,K]);
e = uwld_capture_evidence(camera_e,camera_axis_m,windows);
commands = zeros(F,2);
measurements = nan(F,2);
estimates = nan(F,2);
state = strings(F,1);
confidence = nan(F,1);
accepted = [NaN NaN];
pending = [NaN NaN];
miss = 0;
for f=1:F
    if all(isfinite(accepted)), commands(f,:) = accepted; end
    single_xy = e.xy_m(f,:,1);
    search_xy = e.xy_m(f,:,end);
    has_search = e.peaks(f,end)>=threshold;
    has_single = e.peaks(f,1)>=5.5;
    jump = 2*pitch + 0.025*(t(f)-t(max(f-1,1)));
    if has_search
        measurements(f,:) = search_xy;
    end
    confidence(f) = e.peaks(f,end);
    if ~all(isfinite(accepted)) && has_search
        state(f) = "acquire";
    elseif has_single && miss<=2 && norm(single_xy-accepted)<=jump
        measurements(f,:) = single_xy;
        confidence(f) = e.peaks(f,1);
        state(f) = "update";
    elseif has_search && all(isfinite(pending)) && norm(search_xy-pending)<=jump
        state(f) = "reacquire";
    else
        miss = miss+1;
        pending = measurements(f,:);
        state(f) = "search";
        if all(isfinite(accepted)) && miss<=2, state(f)="hold"; end
        estimates(f,:) = accepted;
        continue
    end
    accepted = measurements(f,:);
    estimates(f,:) = accepted;
    miss = 0;
    pending = [NaN NaN];
end
g = struct('commands_m',commands,'measurements_m',measurements,'estimates_m',estimates, ...
    'status',state,'confidence_z',confidence,'declared',ismember(state,["acquire","reacquire"]), ...
    'first_lock',state=="acquire",'search_peak_z',e.peaks(:,end),'single_peak_z',e.peaks(:,1), ...
    'config',struct('K',K,'threshold',threshold,'tracking_threshold',5.5,'sigma_px',3, ...
    'centroid_radius_px',8,'gate_base_px',2,'speed_m_s',0.025,'max_hold_frames',2, ...
    'reacquire_confirmations',2,'initial_command_m',[0 0],'pixel_pitch_m',pitch, ...
    'command_delay_frames',1));
end
