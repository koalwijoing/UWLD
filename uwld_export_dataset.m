function out = uwld_export_dataset(runs,parent,opts)
% 通用 MATLAB 案例导出。按独立波动种子划分，冻结每帧相机和标签坐标。
arguments
    runs
    parent (1,1) string
    opts.dose (1,1) string {mustBeMember(opts.dose,["low","medium","high"])} = "medium"
    opts.mask_energy (1,1) double {mustBeGreaterThan(opts.mask_energy,0),mustBeLessThan(opts.mask_energy,1)} = .9
    opts.split_seed (1,1) double {mustBeInteger,mustBeNonnegative} = 648101
end
if ~iscell(runs), runs = {runs}; end
runs = runs(:).';
assert(~isempty(runs) && isfolder(parent),'数据集导出需要案例和已有父目录。');
all_seeds = unique(cell2mat(cellfun(@(r) r.wave_seeds(:).',runs,'UniformOutput',false)));
random = RandStream('mt19937ar','Seed',opts.split_seed);
shuffled = all_seeds(randperm(random,numel(all_seeds)));
assignment = repmat("development",size(shuffled));
if numel(shuffled)>=3
    n = max(1,floor(.2*numel(shuffled)));
    assignment(:) = "train";
    assignment(1:n) = "test";
    assignment(n+1:2*n) = "validation";
end
[~,unique_name] = fileparts(tempname(parent));
out = fullfile(parent,"UWLD数据集_"+string(unique_name));
staging = out+".partial";
mkdir(staging);
cleanup = onCleanup(@() discard_partial(staging)); %#ok<NASGU>
parts = {};
for run_index = 1:numel(runs)
    r = runs{run_index};
    p = r.parameters;
    [~,truthReference] = uwld_camera_model(p);
    x_m = r.x_m(:).';
    frames = numel(r.time_s);
    use_half = strcmp(p.display,'half');
    if use_half, x_m = (x_m(1:2:end)+x_m(2:2:end))/2; end
    % 数据集输出从图像左上角计行，y 递减。
    y_m = flip(x_m);
    pitch = x_m(2)-x_m(1);
    n = numel(x_m);
    for si = 1:numel(r.wave_seeds)
        wave_seed = r.wave_seeds(si);
        split = assignment(shuffled==wave_seed);
        sensor = struct('dose',opts.dose,'seed',wave_seed,'level',p.subharmonic_levels);
        clean_w = zeros(n,n,frames,'single');
        camera_e = zeros(n,n,frames,'single');
        visible_mask = false(n,n,frames);
        center = nan(frames,2);
        center_px = center;
        for f = 1:frames
            [halo,fieldInfo] = uwld_halo_frame(r,si,f);
            map = r.waves{si}.ballistic_map_w(:,:,f)+halo;
            if use_half
                map = map(1:2:end,1:2:end)+map(2:2:end,1:2:end) ...
                    +map(1:2:end,2:2:end)+map(2:2:end,2:2:end);
            end
            camera = sensor;
            if truthReference=="ballistic", camera.truth_m = fieldInfo.ballistic_center_m; end
            detection = uwld_localize(double(map),x_m,camera,f);
            center(f,:) = detection.truth_m;
            center_px(f,:) = [(center(f,1)-x_m(1))/pitch,(y_m(1)-center(f,2))/pitch];
            mask = false(n);
            [values,k] = sort(map(:),'descend');
            if sum(values)>0
                stop = find(cumsum(values)>=opts.mask_energy*sum(values),1);
                mask(k(1:stop)) = true;
            end
            clean_w(:,:,f) = single(flipud(map));
            camera_e(:,:,f) = single(flipud(detection.image_e));
            visible_mask(:,:,f) = flipud(mask);
        end
        metrics = r.waves{si}.metrics;
        for aperture = 1:numel(r.aperture_radii_m)
            metrics.("radius"+aperture+"_m") = repmat(r.aperture_radii_m(aperture),frames,1);
        end
        metadata = struct('parameters',p,'camera',sensor,'split',split, ...
            'mask_energy_fraction',opts.mask_energy,'power_units','W/pixel', ...
            'origin','top-left pixel center, zero-based','label_source','synthetic energy mask');
        if isfield(r,'source_version'), metadata.source_version = r.source_version; end
        filename = "run"+run_index+"_seed"+wave_seed+".mat";
        save(fullfile(staging,filename),'clean_w','camera_e','visible_mask','x_m','y_m', ...
            'center','center_px','metrics','metadata','-v7.3');
        metrics.center_col0 = center_px(:,1);
        metrics.center_row0 = center_px(:,2);
        metrics.set = repmat(split,frames,1);
        metrics.data_file = repmat(filename,frames,1);
        metrics.run_index = repmat(run_index,frames,1);
        parts{end+1} = metrics; %#ok<AGROW>
    end
end
% 异孔径案例保留各自的逐帧数据，公共清单只放跨案例共有列。
names = ["data_file","run_index","seed","set","frame","time_s","center_col0","center_row0"];
parts = cellfun(@(t) t(:,names),parts,'UniformOutput',false);
writetable(vertcat(parts{:}),fullfile(staging,'帧清单.csv'),'Encoding','UTF-8');
writetable(table(shuffled(:),assignment(:),'VariableNames',{'wave_seed','split'}), ...
    fullfile(staging,'种子划分.csv'),'Encoding','UTF-8');
info = struct('options',opts,'mask_definition','最亮像素累计达到无噪声光场指定能量比例', ...
    'coordinates','row0 down, column0 right','note','少于三个独立种子时仅作为开发集');
fid = fopen(fullfile(staging,'数据口径.json'),'w','n','UTF-8');
assert(fid>=0);
file_cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(info,'PrettyPrint',true));
clear file_cleanup
[ok,message] = movefile(staging,out);
assert(ok,'%s',message);
end

function discard_partial(staging)
if isfolder(staging)
    % 本目录仅包含本次生成的平面文件。
    files = dir(fullfile(staging,'*.*'));
    for k = 1:numel(files)
        if ~files(k).isdir, delete(fullfile(staging,files(k).name)); end
    end
    rmdir(staging);
end
end
