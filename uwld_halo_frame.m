function [halo,info] = uwld_halo_frame(run,seedIndex,frame)
% Translate the mean halo on the native receive plane, in W per pixel.
[mode,~] = uwld_camera_model(run.parameters);
base = run.scattering.map_w;
halo = base;
info = struct('ballistic_center_m',[NaN NaN],'shift_m',[0 0],'retained_fraction',1);
if mode=="fixed" && nargout<2, return; end

wave = run.waves{seedIndex}.ballistic_map_w(:,:,frame);
x = reshape(run.x_m,1,[]);
mass = sum(wave,'all');
if ~isfinite(mass) || mass<=0, return; end
info.ballistic_center_m = [sum(wave,1)*x.',sum(wave,2).'*x.']/mass;
if mode=="fixed" || ~any(base,'all'), return; end

if isfield(run.scattering,'halo_origin_m')
    origin = run.scattering.halo_origin_m;
else
    p = run.parameters;
    pointing = uwld_source_pointing(p,0);
    origin = pointing(1,1:2)+p.distance_m*tan(pointing(1,3:4));
end
info.shift_m = info.ballistic_center_m-origin;
shift_px = info.shift_m/(x(2)-x(1));
if all(shift_px==0), return; end
kx = floor(shift_px(1));
ky = floor(shift_px(2));
ax = shift_px(1)-kx;
ay = shift_px(2)-ky;
% Same bilinear weights and zero-padding as the 5 m R2-C′ experiment.
halo = (1-ax)*(1-ay)*shift_int(base,kx,ky)+ax*(1-ay)*shift_int(base,kx+1,ky) ...
    +(1-ax)*ay*shift_int(base,kx,ky+1)+ax*ay*shift_int(base,kx+1,ky+1);
info.retained_fraction = sum(halo,'all')/sum(base,'all');
end

function out = shift_int(img,kx,ky)
n = size(img,1);
cols = max(1,1-kx):min(n,n-kx);
rows = max(1,1-ky):min(n,n-ky);
out = zeros(size(img),'like',img);
out(rows+ky,cols+kx) = img(rows,cols);
end
