function prepare_root_cause
out = fileparts(mfilename('fullpath'));
addpath(out);
root = fileparts(fileparts(out));
addpath(root);
q = jsondecode(fileread(fullfile(out,'根因实验协议.json')));
old = fullfile(root,q.source_study);
p = jsondecode(fileread(fullfile(old,'验证协议.json')));
assert(isequal(p.wave_seeds(:),q.wave_seeds(:)));
runs = uwld_load_results(fullfile(root,p.archive_case));
assert(isscalar(runs));
r = runs{1};
x = reshape(r.x_m,1,[]);
edges = reshape(r.edges_m,1,[]);
dx = mean(diff(edges));
radius = p.radius_m;
camX = (x(1:2:end)+x(2:2:end))/2;
scatter = r.scattering.map_w;

for i=1:numel(q.wave_seeds)
    wave = q.wave_seeds(i);
    s = load(fullfile(old,sprintf('回放输入_%d.mat',wave)));
    t = uwld_tracking(r,i,string(p.dose),1,radius,true);
    assert(isequal(t.rows.frame(t.rows.method=="delayed"),s.frame0));
    a = t.rows(t.rows.method=="delayed",:);
    b = t.rows(t.rows.method=="ideal",:);
    assert(isequal(a.power_w(s.included),s.power_w(s.included)));
    actualXY = [a.command_x_m a.command_y_m];
    trueXY = [a.truth_x_m a.truth_y_m];
    truePrev = [NaN NaN; trueXY(1:end-1,:)];
    maps = r.waves{i}.ballistic_map_w;
    n = numel(s.frame0);
    noiselessXY = NaN(n,2);
    noisyPeakXY = NaN(n,2);
    noisyPeak_e = NaN(n,1);
    cleanAtNoisyPeak_e = NaN(n,1);
    cleanPeak_e = NaN(n,1);
    cam = struct('seed',wave,'dose',p.dose,'level',p.archive_constraints.subharmonic_levels,'noise_enabled',false);
    for f = 1:n
        joint = double(maps(:,:,f))+double(scatter);
        c = joint(1:2:end,1:2:end)+joint(2:2:end,1:2:end) ...
            +joint(1:2:end,2:2:end)+joint(2:2:end,2:2:end);
        obs = uwld_localize(c,camX,cam,f);
        noiselessXY(f,:) = obs.estimates_m(2,:);
        image = t.camera_e(:,:,f).';
        [value,ix] = max(image(:));
        [col,row] = ind2sub(size(image),ix);
        noisyPeakXY(f,:) = [camX(col),camX(row)];
        noisyPeak_e(f) = double(value);
        cleanAtNoisyPeak_e(f) = obs.image_e(row,col);
        cleanPeak_e(f) = max(obs.image_e,[],'all');
    end
    cleanPrev = [NaN NaN;noiselessXY(1:end-1,:)];
    cleanPrevPower = disk_series(maps,scatter,x,edges,dx,radius,cleanPrev);
    truePrevPower = disk_series(maps,scatter,x,edges,dx,radius,truePrev);
    valid = s.included;
    deep = valid & s.power_w<q.fade_limit_uW*1e-6;
    restored = s.power_w;
    restored(deep) = b.power_w(deep);
    constant = s.power_w;
    constant(valid) = mean(s.power_w(valid));
    pwr = [s.power_w,restored,cleanPrevPower,truePrevPower,b.power_w,constant,constant];
    assert(all(isfinite(pwr(valid,:)) & pwr(valid,:)>=0,'all'));
    assert(nnz(deep)==sum(s.included & s.power_w<1e-6));
    age = a.command_age_s;
    source = a.command_source_frame;
    deltaX = actualXY-trueXY;
    truthDelay = truePrev-trueXY;
    cameraErr = actualXY-truePrev;
    regular = (source==s.frame0-1) & isfinite(age);
    sumError = (truthDelay + cameraErr)-deltaX;
    assert(all(abs(sumError(regular,:))<1e-17,'all'));
    % 指令源帧的相机峰与无噪期望电子数。
    sourceIndex = source+1;
    known = isfinite(sourceIndex);
    measuredXY = [a.camera_estimate_x_m,a.camera_estimate_y_m];
    posError = hypot(deltaX(:,1),deltaX(:,2));
    truthDelayError = hypot(truthDelay(:,1),truthDelay(:,2));
    cameraError = hypot(cameraErr(:,1),cameraErr(:,2));
    cleanCentroidError = hypot(cleanPrev(:,1)-truePrev(:,1),cleanPrev(:,2)-truePrev(:,2));
    cleanPeakSrc = NaN(n,1); noisyPeakSrc = cleanPeakSrc; cleanAtNoisySrc = cleanPeakSrc;
    emptyOffset = cleanPeakSrc;
    peakAtSource = noisyPeakXY(sourceIndex(known),:);
    estimateSource = measuredXY(sourceIndex(known),:);
    cleanPeakSrc(known) = cleanPeak_e(sourceIndex(known));
    noisyPeakSrc(known) = noisyPeak_e(sourceIndex(known));
    cleanAtNoisySrc(known) = cleanAtNoisyPeak_e(sourceIndex(known));
    emptyOffset(known) = hypot(peakAtSource(:,1)-estimateSource(:,1),peakAtSource(:,2)-estimateSource(:,2));
    totalWindowPower = reshape(sum(maps,[1 2]),[],1)+sum(scatter,'all');
    frame0 = s.frame0;
    info = table(repmat(wave,n,1),frame0,valid,deep,source,age, ...
        a.aperture_in_window,b.aperture_in_window, ...
        posError*1e3,truthDelayError*1e3,cameraError*1e3,cleanCentroidError*1e3, ...
        cleanPeakSrc,noisyPeakSrc,cleanAtNoisySrc,emptyOffset*1e3,totalWindowPower*1e6, ...
        'VariableNames',{'wave_seed','frame0','included','deep','camera_source_frame0','command_age_s', ...
        'actual_in_window','ideal_in_window','pointing_error_mm','pure_delay_error_mm', ...
        'camera_error_mm','noiseless_estimator_error_mm','noiseless_peak_e','noisy_peak_e', ...
        'expected_e_at_noisy_peak','noisy_peak_to_estimate_mm','window_power_uW'});
    info = [info, array2table(1e6*pwr,'VariableNames',q.branches(:).')];
    writetable(info,fullfile(out,sprintf('逐帧根因_%d.csv',wave)));
    save(fullfile(out,sprintf('诊断输入_%d.mat',wave)),'pwr','frame0','valid','deep');
    fprintf('PASS optics %d; %d original valid, %d deep, %d ideal-window\n', ...
        wave,nnz(valid),nnz(deep),nnz(b.aperture_in_window & s.frame0>=2));
end
end

function power = disk_series(maps,scatter,x,edges,dx,radius,xy)
power = NaN(size(xy,1),1);
for i = 2:size(xy,1)
    d = uwld_disk_cells(x,edges,dx,radius,xy(i,:));
    if ~isempty(d.index)
        m = maps(:,:,i);
        power(i) = sum(d.weight.*m(d.index))+sum(d.weight.*scatter(d.index));
    end
end
end

