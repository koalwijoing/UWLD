function d = uwld_current_replay_data(r,seedIndex,dose,radii,options)
% 将一个仿真运行结果转换为相机图、对准指令和孔径功率。
% camera_e 行列沿物理 y、x 递增。power_w 按帧、方法、孔径索引。
% frame0 从 0 起算。included 取实际回放方法和所有孔径的交集。
% 无共同帧时保留原始记录，接收机按自身的通信统计策略判断可用性。
arguments
    r (1,1) struct
    seedIndex (1,1) double {mustBeInteger,mustBePositive} = 1
    dose (1,1) string {mustBeMember(dose,["high","medium","low"])} = "medium"
    radii (1,:) double {mustBePositive,mustBeFinite} = []
    options.IncludeProtected (1,1) logical = false
end
time = r.time_s(:);
nt = numel(time);
assert(nt>=3,'接收端回放包含沿用上一帧和匀速预测。请选择至少 3 帧的动态结果。');
assert(seedIndex<=numel(r.wave_seeds),'所选波动种子不在当前结果内。');
if isempty(radii)
    radii = reshape(r.aperture_radii_m,1,[]);
end
assert(ismember(numel(radii),[1 2]),'接收端回放需要一个或两个接收孔径。');
track = uwld_tracking(r,seedIndex,dose,1,radii,true);
rows = track.rows(track.rows.method~="ideal",:);
rows.method(rows.method=="delayed") = "previous";
methods = ["fixed","previous","velocity"];
frame0 = (0:nt-1).';
power = NaN(nt,numel(methods),numel(radii));
command = NaN(nt,2,numel(methods));
includedByMethod = false(nt,numel(methods),numel(radii));
for a=1:numel(radii)
    for m=1:numel(methods)
        selected = rows(rows.method==methods(m) & rows.radius_m==radii(a),:);
        assert(isequal(selected.frame,frame0),'回放时间序列缺失帧或存在重复帧。');
        power(:,m,a) = selected.power_w;
        command(:,:,m) = [selected.command_x_m,selected.command_y_m];
        includedByMethod(:,m,a) = selected.included_method;
    end
end
includedByRadius = reshape(all(includedByMethod,2),nt,numel(radii));
included = all(includedByRadius,2);
rows.included = included(rows.frame+1);
[~,radiusColumn] = ismember(rows.radius_m,radii);
rows.included_common_radius = includedByRadius(sub2ind(size(includedByRadius), ...
    rows.frame+1,radiusColumn));
rows.comparison_exclusion_reason = rows.method_exclusion_reason;
rows.comparison_exclusion_reason(rows.included_method & ~rows.included_common_radius) = "other_method";
rows.comparison_exclusion_reason(rows.included_common_radius & ~rows.included) = "other_aperture";
ref = rows(rows.method=="fixed" & rows.radius_m==radii(1),:);
source = struct();
if isfield(r,'imported_python')
    source = r.imported_python;
end
p = r.parameters;
intervals = diff(time);
durations = [intervals;intervals(end)];
d = struct('level',p.subharmonic_levels,'seed',r.wave_seeds(seedIndex), ...
    'dose',dose,'frame0',frame0,'time_s',time,'frame_duration_s',durations, ...
    'fps',p.fps,'radii_m',radii,'distance_m',p.distance_m, ...
    'wavelength_m',p.wavelength_m,'window_m',p.window_m, ...
    'methods',methods,'power_w',power,'included',included, ...
    'included_by_method',includedByMethod,'included_by_radius',includedByRadius,'rows',rows, ...
    'truth_xy_m',[ref.truth_x_m,ref.truth_y_m], ...
    'camera_truth_xy_m',track.camera_truth_xy_m, ...
    'measured_xy_m',[ref.camera_estimate_x_m,ref.camera_estimate_y_m], ...
    'command_xy_m',command,'camera_e',track.camera_e,'camera_axis_m',track.camera_axis_m, ...
    'source',source,'input_w',p.input_w,'guide_noise_seed',track.guide_noise_seed);
if options.IncludeProtected
    d.protected = uwld_protected_receiver_stream(r,seedIndex,d);
end
end
