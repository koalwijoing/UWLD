function power_on_w = uwld_centered_aperture_power(run,seedIndex,radius_m)
% Integrate the archived “on” optical power over a centered, fully covered disk.
% Returns [] when the physical grid or requested aperture is unavailable.
power_on_w = [];
x = reshape(run.x_m,1,[]);
edges = reshape(run.edges_m,1,[]);
n = numel(x);
if n<2 || numel(edges)~=n+1, return; end
pitch = mean(diff(edges));
if ~isfinite(pitch) || pitch<=0 || any(~isfinite([x edges])) ...
        || any(abs(diff(edges)-pitch)>1e-9*pitch) ...
        || any(abs((edges(1:end-1)+edges(2:end))/2-x)>1e-9*pitch)
    return
end
disk = uwld_disk_cells(x,edges,pitch,radius_m,[0 0]);
if isempty(disk.index), return; end
ballistic = run.waves{seedIndex}.ballistic_map_w;
scatter = run.scattering.map_w;
if size(ballistic,1)~=n || size(ballistic,2)~=n || ~isequal(size(scatter),[n n]), return; end
ballistic = reshape(ballistic,n*n,[]);
motion = "fixed";
if isfield(run,'parameters'), motion = uwld_camera_model(run.parameters); end
if motion=="comoving"
    joint = double(ballistic(disk.index,:));
    for f=1:size(joint,2)
        halo = uwld_halo_frame(run,seedIndex,f);
        joint(:,f) = joint(:,f)+double(halo(disk.index));
    end
else
    joint = double(ballistic(disk.index,:)) + double(scatter(disk.index));
end
if any(~isfinite(joint) | joint<0,'all'), return; end
power_on_w = (disk.weight.' * joint).';
end
