function s = uwld_protected_receiver_stream(r,seedIndex,d)
% 从现有相机帧生成有延迟和运动约束的孔径指令。
% 只在完整圆孔覆盖接收窗时积分。有效帧不依赖其他跟踪方法。
g = uwld_guarded_tracker(d.camera_e,d.camera_axis_m,d.time_s);
edges = reshape(r.edges_m,1,[]);
x = reshape(r.x_m,1,[]);
pitch = mean(diff(edges));
bound = [edges(1)+max(d.radii_m),edges(end)-max(d.radii_m)];
assert(bound(1)<=bound(2),'接收窗需能完整覆盖所选孔径。');
n = numel(d.frame0);
centers = zeros(n,2);
for k = 2:n
    target = g.commands_m(k,:);
    if g.status(k-1)=="hold"
        target = centers(k-1,:);
    elseif g.status(k-1)=="search" || ~all(isfinite(g.estimates_m(k-1,:)))
        target = [0 0];
    end
    target = min(max(target,bound(1)),bound(2));
    step = target-centers(k-1,:);
    speedLimit = g.config.max_speed_m_s*(d.time_s(k)-d.time_s(k-1));
    if norm(step)>speedLimit
        step = step*(speedLimit/norm(step));
    end
    centers(k,:) = centers(k-1,:)+step;
end
power = NaN(n,1,numel(d.radii_m));
field = r.waves{seedIndex}.ballistic_map_w;
for k = 1:n
    frame = field(:,:,k);
    scatter = uwld_halo_frame(r,seedIndex,k);
    for a = 1:numel(d.radii_m)
        disk = uwld_disk_cells(x,edges,pitch,d.radii_m(a),centers(k,:));
        if isempty(disk.index), continue; end
        power(k,1,a) = sum(disk.weight.*frame(disk.index))+sum(disk.weight.*scatter(disk.index));
    end
end
valid = d.frame0>=2 & reshape(all(isfinite(power) & power>=0,3),n,1);
s = struct('power_w',power,'included',valid,'command_xy_m',centers, ...
    'controller',g.config.version,'observation_status',g.status,'confidence_z',g.confidence_z);
end
