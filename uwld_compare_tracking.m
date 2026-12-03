function result = uwld_compare_tracking(r,seed_index,dose,algorithm)
% 独立对照入口。外部 MATLAB 函数必须输出 N×2 commands_m，单位 m。
arguments
    r (1,1) struct
    seed_index (1,1) double {mustBeInteger,mustBePositive} = 1
    dose (1,1) string = "medium"
    algorithm (1,1) function_handle = @uwld_guarded_tracker
end
d = uwld_current_replay_data(r,seed_index,dose);
trace = algorithm(d.camera_e,d.camera_axis_m,d.time_s);
n = numel(d.frame0);
assert(isstruct(trace) && isfield(trace,'commands_m') && ...
    isnumeric(trace.commands_m) && isreal(trace.commands_m) && isequal(size(trace.commands_m),[n,2]), ...
    'UWLD:TrackerOutput','跟踪插件必须返回 commands_m，大小为帧数×2。');
center = trace.commands_m;
method_count = numel(d.methods)+1;
radii = d.radii_m;
extra_power = nan(n,1,numel(radii));
x = r.x_m(:).';
p = mean(diff(x));
maps = r.waves{seed_index}.ballistic_map_w;
for frame = 2:n
    if any(~isfinite(center(frame,:))), continue; end
    joint = maps(:,:,frame)+uwld_halo_frame(r,seed_index,frame);
    for a = 1:numel(radii)
        weights = uwld_disk_cells(x,r.edges_m,p,radii(a),center(frame,:));
        if isempty(weights.index), continue; end
        extra_power(frame,1,a) = dot(weights.weight,joint(weights.index));
    end
end
powers = cat(2,d.power_w,extra_power);
common = d.included & squeeze(all(isfinite(extra_power),3));
assert(any(common),'追加对照方法没有与其他方法共同有效的帧。');
ook = uwld_replay_ook(powers,d.frame0,d.seed,common,d.fps,d.input_w,r.parameters);
commands = cat(3,d.command_xy_m,center);
error2 = sum((commands-d.truth_xy_m).^2,2);
pointing_rms = reshape(sqrt(mean(error2(common,:),1)),[],1);
methods = [d.methods,string(func2str(algorithm))];
rows = cell(numel(radii)*method_count,7);
for a = 1:numel(radii)
    for j = 1:method_count
        k = (a-1)*method_count+j;
        rows(k,:) = {methods(j),radii(a),nnz(common),mean(powers(common,j,a)), ...
            pointing_rms(j),ook.total_errors(j,a),ook.total_ber(j,a)};
    end
end
result = struct('summary',cell2table(rows,'VariableNames',{'method','radius_m', ...
    'common_frames','mean_power_w','pointing_rms_m','bit_errors','ber'}), ...
    'time_s',d.time_s,'common',common,'power_w',powers,'commands_m',commands, ...
    'truth_m',d.truth_xy_m,'extra_trace',trace,'ook',ook);
end
