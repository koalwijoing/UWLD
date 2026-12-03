function T = uwld_view_reference(r,seedIndex,rowIndices,columnIndices)
% 从未裁的原始归档计算完整场及相机合并前的可见窗参考量。
% 物理坐标与原归档同向。局部原点为可见窗像素中心的平均位置。
arguments
    r (1,1) struct
    seedIndex (1,1) double {mustBeInteger,mustBePositive}
    rowIndices (1,:) double {mustBeInteger,mustBePositive}
    columnIndices (1,:) double {mustBeInteger,mustBePositive}
end
x = reshape(r.x_m,1,[]);
nt = numel(r.time_s);
field = r.waves{seedIndex}.ballistic_map_w;
scatter = r.scattering.map_w;
motion = "fixed";
truthReference = "joint";
if isfield(r,'parameters'), [motion,truthReference] = uwld_camera_model(r.parameters); end
n = numel(x);
assert(n>=2 && all(isfinite(x)) && all(diff(x)>0) && ...
    size(field,1)==n && size(field,2)==n && size(field,3)==nt && isequal(size(scatter),[n n]));
assert(~isempty(rowIndices) && ~isempty(columnIndices) && all(diff(rowIndices)==1) && ...
    all(diff(columnIndices)==1) && rowIndices(end)<=n && columnIndices(end)<=n, ...
    'UWLD:Crop','光场裁窗必须为非空、连续且在原始网格内。');
origin = [mean(x(columnIndices)),mean(x(rowIndices))];
fullPower = zeros(nt,1);
visiblePower = zeros(nt,1);
fullXY = nan(nt,2);
visibleXY = nan(nt,2);
for f=1:nt
    if motion=="comoving", scatter = uwld_halo_frame(r,seedIndex,f); end
    map = field(:,:,f)+scatter;
    assert(all(isfinite(map) & map>=0,'all'),'光场各像素功率应有限且非负。');
    [fullPower(f),fullXY(f,:)] = power_and_center(map,x,x);
    [visiblePower(f),visibleXY(f,:)] = power_and_center(map(rowIndices,columnIndices),x(columnIndices),x(rowIndices));
    if truthReference=="ballistic"
        [~,fullXY(f,:)] = power_and_center(field(:,:,f),x,x);
        [~,visibleXY(f,:)] = power_and_center(field(rowIndices,columnIndices,f), ...
            x(columnIndices),x(rowIndices));
    end
end
localVisible = visibleXY-origin;
delta = hypot(visibleXY(:,1)-fullXY(:,1),visibleXY(:,2)-fullXY(:,2));
T = table((1:nt).',reshape(r.time_s,[],1),fullPower,visiblePower,visiblePower./fullPower, ...
    fullXY(:,1),fullXY(:,2),visibleXY(:,1),visibleXY(:,2),localVisible(:,1),localVisible(:,2), ...
    repmat(origin(1),nt,1),repmat(origin(2),nt,1),delta,'VariableNames', ...
    {'frame','time_s','full_field_power_w','visible_fov_power_w','visible_fraction', ...
    'truth_full_field_x_m','truth_full_field_y_m','truth_visible_fov_x_m','truth_visible_fov_y_m', ...
    'truth_visible_local_x_m','truth_visible_local_y_m','view_origin_x_m','view_origin_y_m','center_difference_m'});
end

function [power,xy] = power_and_center(map,x,y)
power=sum(map,'all');
xy=[NaN NaN];
if power>0
    xy=[sum(map,1)*x.',sum(map,2).'*y.']/power;
end
end
