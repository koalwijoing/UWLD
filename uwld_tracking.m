function z = uwld_tracking(r,seedIndex,dose,delays,apertures,replay)
% Compare three positions of a circular receive aperture on identical optical frames.
% Rows are y, columns x; powers are W per native pixel. Camera bins are 2x2
% sums, as in the 6F localization baseline. A delayed controller sees
% only the specified earlier noisy image; the guide image covers the full window.
arguments
    r (1,1) struct
    seedIndex (1,1) double {mustBeInteger,mustBePositive} = 1
    dose (1,1) string {mustBeMember(dose,["high","medium","low"])} = "medium"
    delays (1,:) double {mustBeInteger,mustBePositive,mustBeNonempty} = 1
    apertures (1,:) double {mustBePositive,mustBeFinite} = []
    replay (1,1) logical = false
end
assert(numel(unique(delays))==numel(delays),'延迟档位不能重复。');
assert(~replay || isequal(delays,1),'接收端联合回放支持一帧指令延迟。');
nMethods = 2+numel(delays)+double(replay);
warmup = max(delays);
assert(seedIndex<=numel(r.waves),'所选波动种子不在结果内。');
wave = r.waves{seedIndex};
axis_m = reshape(r.x_m,1,[]);
archivedRadii = reshape(r.aperture_radii_m,1,[]);
radiusList = apertures;
if isempty(radiusList), radiusList = archivedRadii; end
assert(numel(unique(radiusList))==numel(radiusList),'接收孔径半径不能重复。');
t = r.time_s(:);
n = numel(axis_m);
nt = numel(t);
nr = numel(radiusList);
seed = r.wave_seeds(seedIndex);
level = r.parameters.subharmonic_levels;
[motion,truthReference] = uwld_camera_model(r.parameters);
scatter = r.scattering.map_w;
native = wave.ballistic_map_w;
assert(n>=6 && mod(n,2)==0 && numel(r.edges_m)==n+1 && all(diff(axis_m)>0) ...
    && size(native,1)==n && size(native,2)==n && size(native,3)==nt ...
    && isequal(size(scatter),[n n]) && height(wave.metrics)==nt, ...
    '跟踪分析需要同一接收面的方形均匀网格与逐帧功率。');
assert(nt>0 && all(isfinite(t)) && all(diff(t)>0) && all(isfinite(radiusList) & radiusList>0), ...
    '时间轴或接收孔径无效。');
pitch = mean(diff(axis_m));
edges = reshape(r.edges_m,1,[]);
assert(max(abs(diff(edges)-pitch))<1e-9*pitch && ...
    max(abs((edges(1:end-1)+edges(2:end))/2-axis_m))<1e-9*pitch, ...
    '接收面像素边界和中心坐标不匹配。');

cameraAxis = (axis_m(1:2:end)+axis_m(2:2:end))/2;
cameraConfig = struct('dose',dose,'seed',seed,'level',level,'noise_enabled',true);
if replay
    cameraImages = zeros(numel(cameraAxis),numel(cameraAxis),nt,'single');
    cameraTruth = NaN(nt,2);
    warmup = 2;
end
truth = NaN(nt,2);
measured = NaN(nt,2);
command = NaN(nt,2,nMethods);
command(:,:,1) = 0;
sourceFrame = NaN(nt,nMethods-2);
holdEstimate = false(nt,nMethods-2);
ballistic = NaN(nt,nMethods,nr);
scattered = NaN(nt,nMethods,nr);
inWindow = false(nt,nMethods,nr);
base = cell(1,nr);
for a=1:nr
    base{a} = uwld_disk_cells(axis_m,edges,pitch,radiusList(a),[0 0]);
end

for f=1:nt
    directMap = native(:,:,f);
    if motion=="comoving"
        scatter = uwld_halo_frame(r,seedIndex,f);
    end
    joint = directMap + scatter;
    reference = joint;
    if truthReference=="ballistic", reference = directMap; end
    mass = sum(reference,'all');
    if mass>0 && isfinite(mass)
        truth(f,:) = [sum(reference,1)*axis_m.',sum(reference,2).'*axis_m.']/mass;
    end
    cameraMap = joint(1:2:end,1:2:end)+joint(2:2:end,1:2:end) ...
        +joint(1:2:end,2:2:end)+joint(2:2:end,2:2:end);
    if truthReference=="ballistic", cameraConfig.truth_m = truth(f,:); end
    obs = uwld_localize(cameraMap,cameraAxis,cameraConfig,f);
    measured(f,:) = obs.estimates_m(2,:); % thresholded component containing peak
    command(f,:,2) = truth(f,:);
    for j = 1:numel(delays)
        earlier = f-delays(j);
        if earlier<1
            command(f,:,j+2) = [0 0];
        elseif all(isfinite(measured(earlier,:)))
            command(f,:,j+2) = measured(earlier,:);
            sourceFrame(f,j) = earlier-1;  % zero-based archive frame
        else
            command(f,:,j+2) = command(f-1,:,j+2);
            sourceFrame(f,j) = sourceFrame(f-1,j);
            holdEstimate(f,j) = true;
        end
    end
    if replay
        % 匀速预测沿用同一相机的两个历史观测。任一缺失时保持最近可用位置。
        cameraImages(:,:,f) = single(obs.image_e);
        cameraTruth(f,:) = obs.truth_m;
        command(f,:,end) = command(f,:,3);
        sourceFrame(f,end) = sourceFrame(f,1);
        holdEstimate(f,end) = true;
        if f>=3 && all(isfinite(measured(f-2:f-1,:)),'all')
            velocity = (measured(f-1,:)-measured(f-2,:))/(t(f-1)-t(f-2));
            command(f,:,end) = measured(f-1,:)+velocity*(t(f)-t(f-1));
            holdEstimate(f,end) = false;
        end
    end

    for a=1:nr
        for m=1:nMethods
            if m==1
                stencil = base{a};
            else
                stencil = uwld_disk_cells(axis_m,edges,pitch,radiusList(a),command(f,:,m));
            end
            if isempty(stencil.index), continue; end
            inWindow(f,m,a) = true;
            ballistic(f,m,a) = sum(stencil.weight.*directMap(stencil.index));
            scattered(f,m,a) = sum(stencil.weight.*scatter(stencil.index));
        end
    end
end

delayedNames = "delayed_"+string(delays)+"_frames";
delayedNames(delays==1) = "delayed";
methods = ["fixed","ideal",delayedNames];
if replay, methods(end+1) = "velocity"; end
blocks = cell(nMethods,nr);
stats = cell(nMethods,nr);
for a=1:nr
    % Every method uses the same retained frames for this radius.
    ready = (1:nt).'>warmup;
    hasTruth = all(isfinite(truth),2);
    valid = ready & hasTruth & all(inWindow(:,:,a),2);
    archiveColumn = find(archivedRadii==radiusList(a),1);
    fixedBall = NaN(nt,1);
    fixedSca = NaN(nt,1);
    if ~isempty(archiveColumn)
        fixedBall = wave.metrics.("aperture"+archiveColumn+"_ballistic_w");
        fixedSca = wave.metrics.("aperture"+archiveColumn+"_scatter_w");
    end
    for m=1:nMethods
        c = command(:,:,m);
        err = hypot(c(:,1)-truth(:,1),c(:,2)-truth(:,2));
        b = ballistic(:,m,a);
        s = scattered(:,m,a);
        total = b+s;
        T = table(repmat(level,nt,1),repmat(seed,nt,1),(0:nt-1).',t, ...
            repmat(methods(m),nt,1),repmat(radiusList(a),nt,1),total,valid, ...
            truth(:,1),truth(:,2),c(:,1),c(:,2),err,b,s, ...
            measured(:,1),measured(:,2),all(isfinite(measured),2),inWindow(:,m,a), ...
            'VariableNames',{'level','seed','frame','time_s','method','radius_m','power_w','included', ...
                'truth_x_m','truth_y_m','command_x_m','command_y_m','pointing_error_m', ...
                'ballistic_w','scatter_w','camera_estimate_x_m','camera_estimate_y_m', ...
                'camera_estimate_valid','aperture_in_window'});
        reason = repmat("included",nt,1);
        reason(~isfinite(total) | total<0) = "invalid_power";
        reason(~T.aperture_in_window) = "aperture_outside_window";
        reason(~all(isfinite(c),2)) = "invalid_command";
        reason(~hasTruth) = "invalid_truth";
        reason(~ready) = "warmup";
        T.included_method = reason=="included";
        T.method_exclusion_reason = reason;
        T.held_after_invalid = false(nt,1);
        T.command_source_frame = NaN(nt,1);
        T.command_age_s = NaN(nt,1);
        if m>=3
            usedSource = sourceFrame(:,m-2);
            T.held_after_invalid = holdEstimate(:,m-2);
            T.command_source_frame = usedSource;
            known = isfinite(usedSource);
            T.command_age_s(known) = t(known)-t(usedSource(known)+1);
        end
        T.archived_fixed_w = NaN(nt,1);
        T.fixed_residual_w = NaN(nt,1);
        T.fixed_ballistic_residual_w = NaN(nt,1);
        T.fixed_scatter_residual_w = NaN(nt,1);
        if m==1
            T.archived_fixed_w = fixedBall+fixedSca;
            T.fixed_residual_w = total-T.archived_fixed_w;
            T.fixed_ballistic_residual_w = b-fixedBall;
            T.fixed_scatter_residual_w = s-fixedSca;
        end
        blocks{m,a} = T;
        use = total(valid);
        meanW = mean(use);
        sdW = std(use,1);
        SI = NaN;
        if meanW>0, SI = (sdW/meanW)^2; end
        stats{m,a} = table(level,seed,methods(m),radiusList(a),numel(use), ...
            meanW,sdW,SI,sqrt(mean(err(valid).^2)), ...
            'VariableNames',{'level','seed','method','radius_m','n_frames', ...
            'mean_power_w','sd_power_w','scintillation','pointing_rms_m'});
    end
end
z = struct('rows',vertcat(blocks{:}),'summary',vertcat(stats{:}), ...
    'dose',dose,'camera_pitch_m',2*pitch,'guide_noise_seed',650671, ...
    'power_model',"piecewise_constant_native_pixel_power_exact_disk_area", ...
    'camera_model',"half_grid_peak_component_MATLAB", ...
    'delay_model',"previous_frame_zero_order_hold_full_window_guide", ...
    'first_frame_excluded',true);
if nargin>=4
    z.delay_frames = delays;
    z.delay_model = "past_frame_zero_order_hold_full_window_guide";
end
if replay
    z.camera_e = cameraImages;
    z.camera_axis_m = cameraAxis;
    z.camera_truth_xy_m = cameraTruth;
end
end
