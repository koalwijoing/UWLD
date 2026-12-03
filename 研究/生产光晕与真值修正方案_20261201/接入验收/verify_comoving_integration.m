function verify_comoving_integration
here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(fileparts(here)));
addpath(root,'-begin');
check_archived_shift(root);
p = uwld_defaults();
p.grid = 96; p.layers = 20; p.turbulence = false;
p.frames = 5; p.packets = 4096; p.directions = 16;
p.pointing_series = [0,0.00015,0,0,0; .16,0.00065,-0.0002,0,0];
r = uwld_run(p);
assert(strcmp(r.parameters.halo_motion,'comoving') && strcmp(r.parameters.truth_reference,'ballistic'));
assert(isequal(r.scattering.halo_origin_m,[0.00015 0]));
assert(sum(r.scattering.map_w,'all')>0 && any(r.waves{1}.metrics.halo_shift_x_m>0.0004));
legacy = p;
legacy.halo_motion = 'fixed';
legacy.truth_reference = 'joint';
old = uwld_run(legacy);
assert(old.execution.scatter_cache_hit,'散射缓存键受到了接收端口径影响。');
assert(isequal(old.waves{1}.ballistic_map_w,r.waves{1}.ballistic_map_w));
assert(isequal(old.scattering.aperture_w,r.scattering.aperture_w));
assert(isequal(old.scattering.map_w,r.scattering.map_w));
x = r.x_m; n = numel(x); metrics = r.waves{1}.metrics;
t = uwld_tracking(r,1,"medium",1,[],true);
d = uwld_current_replay_data(r,1,"medium",[],IncludeProtected=true);
ref = uwld_view_reference(r,1,4:n-3,5:n-2);
truth = [metrics.ballistic_center_x_m metrics.ballistic_center_y_m];
assert(max(abs(ref{:,{'truth_full_field_x_m','truth_full_field_y_m'}}-truth),[],'all')<1e-15);
assert(max(abs(d.truth_xy_m-truth),[],'all')<1e-15);
assert(max(abs(t.camera_truth_xy_m-truth),[],'all')<1e-15);
last = r.waves{1}.ballistic_map_w(:,:,end) + uwld_halo_frame(r,1,p.frames);
assert(abs(ref.full_field_power_w(end)-sum(last,'all'))<1e-18);

for a=1:numel(r.aperture_radii_m)
    radius = r.aperture_radii_m(a);
    disk = uwld_disk_cells(x,r.edges_m,mean(diff(x)),radius,[0 0]);
    power = uwld_centered_aperture_power(r,1,radius);
    rows = t.rows(t.rows.method=="fixed" & t.rows.radius_m==radius,:);
    for f=1:p.frames
        halo = uwld_halo_frame(r,1,f);
        expected = sum(disk.weight.*halo(disk.index));
        assert(abs(metrics.("aperture"+a+"_scatter_w")(f)-expected)<1e-20);
        assert(abs(rows.scatter_w(f)-expected)<1e-20);
        assert(abs(power(f)-d.power_w(f,1,a))<1e-10*power(f), ...
            '孔径 %d 帧 %d: %.17g 与 %.17g W',a,f,power(f),d.power_w(f,1,a));
    end
end
guarded = uwld_guarded_scores(r,1,d,d.protected.command_xy_m);
assert(~isempty(guarded));
plugin = uwld_compare_tracking(r);
assert(~isempty(plugin.summary));

work = tempname(here);
mkdir(work);
cleanup = onCleanup(@() rmdir(work,'s')); %#ok<NASGU>
folder = uwld_export(r,work);
loaded = uwld_load_results(string(folder));
assert(isequaln(r,loaded{1}));
dataset = uwld_export_dataset(loaded,string(work));
ds = dir(fullfile(dataset,'run1_seed*.mat'));
seq = load(fullfile(ds.folder,ds.name),'center','clean_w','metadata');
assert(max(abs(seq.center-truth),[],'all')<1e-15);
half = last(1:2:end,1:2:end)+last(2:2:end,1:2:end)+last(1:2:end,2:2:end)+last(2:2:end,2:2:end);
assert(isequal(seq.clean_w(:,:,end),single(flipud(half))));
assert(strcmp(seq.metadata.parameters.truth_reference,'ballistic'));
legacy = p; legacy.distance_m = 10;
[a,b] = uwld_camera_model(legacy);
assert(a=="fixed" && b=="joint");
fprintf('PASS 5 m run, cache, dual aperture, tracking, replay, crop, plugin, export/load/dataset, 10 m policy\n');
end

function check_archived_shift(root)
s = load(fullfile(root,'研究','动态散射阶段四短序列_20261129','结果','连续光场与统计.mat'), ...
    'x_m','ballistic','static_scatter');
x = reshape(s.x_m,1,[]);
n = numel(x);
ext = [x(1)-(x(2)-x(1)),x,x(end)+(x(2)-x(1))];
[X,Y] = meshgrid(x);
Z = zeros(n+2);
Z(2:end-1,2:end-1) = s.static_scatter;
r = struct('parameters',struct('halo_motion','comoving','truth_reference','ballistic'), ...
    'x_m',x,'scattering',struct('map_w',s.static_scatter,'halo_origin_m',[0 0]),'waves',{{}});
maxError = 0;
worstRetention = 1;
for w=1:size(s.ballistic,4)
    r.waves{1} = struct('ballistic_map_w',s.ballistic(:,:,:,w));
    for f=1:size(s.ballistic,3)
        frame = s.ballistic(:,:,f,w);
        cx = sum(frame.*X,'all')/sum(frame,'all');
        cy = sum(frame.*Y,'all')/sum(frame,'all');
        expected = interp2(ext,ext,Z,X-cx,Y-cy,'linear',0);
        [got,info] = uwld_halo_frame(r,1,f);
        maxError = max(maxError,max(abs(got-expected),[],'all'));
        worstRetention = min(worstRetention,info.retained_fraction);
        assert(all(got>=0,'all') && info.retained_fraction<=1+1e-12);
    end
end
assert(maxError<1e-19);
% Zero translation must return the base map exactly.
[~,info] = uwld_halo_frame(r,1,1);
r.scattering.halo_origin_m = info.ballistic_center_m;
assert(isequal(uwld_halo_frame(r,1,1),r.scattering.map_w));
fprintf('PASS 60 archived fields: independent bilinear oracle max %.3g W, min retained %.4f\n', maxError,worstRetention);
end
