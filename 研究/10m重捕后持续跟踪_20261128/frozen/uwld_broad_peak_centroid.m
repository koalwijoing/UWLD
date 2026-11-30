function out = uwld_broad_peak_centroid(camera_e, camera_axis_m, time_s)
% UWLD_GUARDED_TRACKER 全图空间滤波找光斑，拒绝孤立跳变，以一帧延迟发送指令。
% camera_e 的行、列分别对应沿 +y、+x 递增的坐标，读数可为负。
% commands_m(t,:) 只使用 t 之前的图像。尚未捕获时，指令停留在物理光轴。
% status(t) 是读完图像 t 后的状态，控制作用从 t+1 帧开始。
arguments
    camera_e {mustBeNumeric,mustBeReal,mustBeFinite}
    camera_axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    time_s {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
end
axis_m = double(camera_axis_m(:));
time_s = double(time_s(:));
n = numel(axis_m);
nt = numel(time_s);
assert(n>=7 && nt>=1 && ndims(camera_e)<=3 && size(camera_e,1)==n && ...
    size(camera_e,2)==n && size(camera_e,3)==nt, ...
    '相机网格须为 N×N×帧数，并与空间和时间坐标匹配。');
pitch = mean(diff(axis_m));
assert(pitch>0 && all(abs(diff(axis_m)-pitch)<pitch*1e-8) && all(diff(time_s)>0), ...
    '相机物理坐标须等距递增，时间须严格递增。');

cfg = struct('version',"guarded-centroid-r16-broad-anchor",'filter_sigma_px',3, ...
    'filter_support_sigma',3,'centroid_radius_px',16,'anchor_sigma_px',8,'min_peak_z',5.5, ...
    'motion_allowance_px',2,'max_speed_m_s',0.025,'max_hold_frames',2, ...
    'reacquire_confirmations',2,'initial_command_m',[0 0], ...
    'command_delay_frames',1,'pixel_pitch_m',pitch);
radius = ceil(cfg.filter_support_sigma*cfg.filter_sigma_px);
kernel = exp(-0.5*((-radius:radius)/cfg.filter_sigma_px).^2);
kernel = kernel/sum(kernel);
% 零填充处仅累加实际存在的像素。对应线性滤波器的噪声尺度也随位置调整。
noise_scale = sqrt(conv2(kernel(:).^2,kernel.^2,ones(n),'same'));
anchorRadius = ceil(cfg.filter_support_sigma*cfg.anchor_sigma_px);
anchorKernel = exp(-0.5*((-anchorRadius:anchorRadius)/cfg.anchor_sigma_px).^2);
anchorKernel = anchorKernel/sum(anchorKernel);

commands = zeros(nt,2);
estimates = nan(nt,2);
measurements = nan(nt,2);
peak_z = zeros(nt,1);
status = strings(nt,1);
accepted = [NaN NaN];
pending = [NaN NaN];
miss_count = 0;
for t = 1:nt
    if all(isfinite(accepted))
        commands(t,:) = accepted;
    else
        commands(t,:) = cfg.initial_command_m;
    end
    frame = double(camera_e(:,:,t));
    background = median(frame(:));
    residual = frame-background;
    noise_sd = max(1.4826*median(abs(residual(:))),eps(max(1,max(abs(frame(:))))));
    smoothed = conv2(kernel(:),kernel,residual,'same');
    scores = smoothed./(noise_sd*noise_scale);
    [peak_z(t),ix] = max(scores(:));
    [row,col] = ind2sub([n n],ix);
    if peak_z(t)>=cfg.min_peak_z
        % Keep the fine detector, but use the broad envelope to center the moment.
        wide = conv2(anchorKernel(:),anchorKernel,residual,'same');
        rr = max(1,row-cfg.centroid_radius_px):min(n,row+cfg.centroid_radius_px);
        cc = max(1,col-cfg.centroid_radius_px):min(n,col+cfg.centroid_radius_px);
        local = wide(rr,cc);
        local((rr(:)-row).^2+(cc-col).^2>cfg.centroid_radius_px^2) = -Inf;
        [~,anchor] = max(local(:));
        [ii,jj] = ind2sub(size(local),anchor);
        row = rr(ii);
        col = cc(jj);
        rr = max(1,row-cfg.centroid_radius_px):min(n,row+cfg.centroid_radius_px);
        cc = max(1,col-cfg.centroid_radius_px):min(n,col+cfg.centroid_radius_px);
        disk = (rr(:)-row).^2+(cc-col).^2<=cfg.centroid_radius_px^2;
        weight = max(smoothed(rr,cc)-noise_sd*noise_scale(rr,cc),0).*disk;
        mass = sum(weight,'all');
        measurements(t,:) = [sum(weight,1)*axis_m(cc), sum(weight,2).'*axis_m(rr)]/mass;
    end
    candidate = measurements(t,:);
    has_candidate = all(isfinite(candidate));
    dt = time_s(t)-time_s(max(t-1,1));
    jump_limit = cfg.motion_allowance_px*pitch + cfg.max_speed_m_s*dt;
    if has_candidate && ~all(isfinite(accepted))
        status(t) = "acquire";
    elseif has_candidate && miss_count<=cfg.max_hold_frames && norm(candidate-accepted)<=jump_limit
        status(t) = "update";
    elseif has_candidate && all(isfinite(pending)) && norm(candidate-pending)<=jump_limit
        % 前一帧的全图候选已有相同位置附近的证据。
        status(t) = "reacquire";
    else
        miss_count = miss_count+1;
        pending = candidate;
        if all(isfinite(accepted)) && miss_count<=cfg.max_hold_frames
            status(t) = "hold";
        else
            status(t) = "search";
        end
        estimates(t,:) = accepted;
        continue
    end
    accepted = candidate;
    estimates(t,:) = accepted;
    pending = [NaN NaN];
    miss_count = 0;
end
out = struct('commands_m',commands,'measurements_m',measurements, ...
    'estimates_m',estimates,'status',status,'confidence_z',peak_z,'config',cfg);
end
