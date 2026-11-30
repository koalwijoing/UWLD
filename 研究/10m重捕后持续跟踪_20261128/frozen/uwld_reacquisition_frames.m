function d = uwld_reacquisition_frames(v,scatter,cfg,stress,threshold_w,secondary)
if nargin<6, secondary=false; end
x = v.x_m;
edges = v.edge_m;
nt = numel(v.time_s);
frame0 = (0:nt-1).';
radii = cfg.radii_mm*1e-3;
pitch = mean(diff(x));
xc = (x(1:2:end)+x(2:2:end))/2;
camera = struct('dose',cfg.camera_dose,'seed',v.meta.seed, ...
    'level',v.meta.parameters.subharmonic_levels,'noise_enabled',true);
observed = zeros(numel(xc),numel(xc),nt,'single');
measured = NaN(nt,2);
truth = NaN(nt,2);
baseline = zeros(nt,2,3);
maps = v.ballistic_w+scatter;
isDark = false(nt,1);
shiftClip = zeros(nt,1);
if stress
    cuts = [cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
    for k=1:size(cuts,1)
        isDark = isDark | (frame0>=cuts(k,1) & frame0<=cuts(k,2));
    end
    for k = find(frame0>cfg.long_loss_frame0_inclusive(2)).'
        raw = v.ballistic_w(:,:,k);
        delta = reshape(cfg.post_long_return_shift_native_pixels_xy,1,2);
        shifted = translate(raw,delta);
        if secondary && frame0(k)>=cfg.secondary_first_frame0 && frame0(k)<=cfg.secondary_last_frame0
            ramp = min([1,(frame0(k)-cfg.secondary_first_frame0+1)/cfg.secondary_ramp_frames, ...
                (cfg.secondary_last_frame0-frame0(k)+1)/cfg.secondary_ramp_frames]);
            alpha = cfg.secondary_max_fraction*ramp;
            direction = 1-2*mod(v.meta.seed,2);
            other = translate(raw,delta+[direction*cfg.secondary_separation_px 0]);
            shifted = (1-alpha)*shifted+alpha*other;
        end
        maps(:,:,k) = shifted+scatter;
        shiftClip(k) = max(0,1-sum(shifted,'all')/sum(raw,'all'));
    end
    maps(:,:,isDark) = 0;
end
if secondary, assert(max(shiftClip)<0.005,'Synthetic secondary image clips too much power.'); end
for k = 1:nt
    if k>1
        baseline(k,:,2) = baseline(k-1,:,2);
        if all(isfinite(measured(k-1,:))), baseline(k,:,2)=measured(k-1,:); end
        baseline(k,:,3) = baseline(k,:,2);
        if k>2 && all(isfinite(measured(k-2:k-1,:)),'all')
            dxy = measured(k-1,:)-measured(k-2,:);
            dt = v.time_s(k)-v.time_s(k-1);
            baseline(k,:,3) = measured(k-1,:)+dxy*(dt/(v.time_s(k-1)-v.time_s(k-2)));
        end
    end
    spot = maps(:,:,k);
    total = sum(spot,'all');
    if total>0
        truth(k,:) = [sum(spot,1)*x.',sum(spot,2).'*x.']/total;
    end
    half = spot(1:2:end,1:2:end)+spot(2:2:end,1:2:end)+spot(1:2:end,2:2:end)+spot(2:2:end,2:2:end);
    obs = uwld_localize(half,xc,camera,k);
    observed(:,:,k) = single(obs.image_e);
    measured(k,:) = obs.estimates_m(2,:);
end
[guarded,state,limited,score,filtered] = uwld_test_guarded_control(observed,xc,v.time_s,edges,max(radii));
assert(all(vecnorm(diff(guarded),2,2)<=0.025*diff(v.time_s)+1e-12));
prefix = uwld_test_guarded_control(observed(:,:,1:52),xc,v.time_s(1:52),edges,max(radii));
assert(isequal(guarded(1:52,:),prefix));
command = cat(3,baseline,guarded);
power = NaN(nt,4,numel(radii));
for a=1:numel(radii)
    for k=1:nt
        spot = maps(:,:,k);
        for m=1:4
            ap = uwld_disk_cells(x,edges,pitch,radii(a),command(k,:,m));
            if ~isempty(ap.index)
                power(k,m,a) = sum(ap.weight.*spot(ap.index));
            end
        end
    end
end
assert(all(power(isDark,[1 4],:)==0,'all'));
eligible = frame0>=cfg.startup_frames;
common = eligible & all(isfinite(power),[2 3]);
d = struct('camera_e',observed,'camera_axis_m',xc,'maps_w',maps,'truth',truth,'estimate',measured,'filtered',filtered, ...
    'score',score,'state',state,'limited',limited,'command',command,'power_w',power, ...
    'frame0',frame0,'time_s',v.time_s(:),'camera_pitch_m',mean(diff(xc)), ...
    'threshold_w',threshold_w,'dark',isDark,'translation_loss',shiftClip, ...
    'radii_mm',cfg.radii_mm,'eligible',eligible,'common',common);
end

function out = translate(img,xy)
n = size(img,1);
cols = max(1,1-xy(1)):min(n,n-xy(1));
rows = max(1,1-xy(2)):min(n,n-xy(2));
out = zeros(size(img));
out(rows+xy(2),cols+xy(1)) = img(rows,cols);
end

