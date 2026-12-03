function r = uwld_import_python(folder,level,seed)
%UWLD_IMPORT_PYTHON 读取 Python 仿真工作台的 config.json 与 fields.npz。
%   返回 uwld_run 格式的数据。三模式对照目录返回 0/3/6 级元胞数组。
%   正式 6F 归档另支持 (folder,level,seed)，只校验并读取所选的一条序列，返回结构体。
%   仅在系统临时目录展开 NPY 数组。历史文件保持原格式。
arguments
    folder (1,1) string
    level double = []
    seed double = []
end
assert(isfolder(folder),'请选择 Python 仿真结果目录。');
if ~isempty(level) || ~isempty(seed)
    assert(isscalar(level) && isscalar(seed) && isfile(fullfile(folder,'共同散射背景.npz')), ...
        '选读单条序列需要正式 6F 归档、一个子谐波级数和一个波动种子。');
    runs = read6F(folder,level,seed);
    r = runs{1};
    return
end
if isfile(fullfile(folder,'comparison.json'))
    comparison = readJson(fullfile(folder,'comparison.json'));
    assert(strcmp(comparison.status,'complete'),'Python 三模式对照尚未完成。');
    levels = [0,3,6];
    r = cell(1,3);
    for i = 1:3
        r{i} = readRun(fullfile(folder,"mode"+levels(i)));
        assert(r{i}.parameters.subharmonic_levels == levels(i), ...
            '三模式目录与存档实际子谐波级数不一致。');
    end
elseif isfile(fullfile(folder,'config_input.json')) && isfile(fullfile(folder,'共同散射背景.npz'))
    r = read6F(folder);
else
    r = readRun(folder);
end
end

function r = readRun(folder)
configFile = fullfile(folder,'config.json');
npzFile = fullfile(folder,'fields.npz');
resultFile = fullfile(folder,'result.json');
assert(isfile(configFile) && isfile(npzFile), ...
    '目录中找不到 Python 仿真配置 config.json 和字段归档 fields.npz。');
cfg = readJson(configFile);
assert(cfg.schema == 1,'暂不支持此 Python 仿真配置版本。');
p = cfg.parameters_si;
if isfield(cfg,'turbulence_spectrum')
    p.turbulence_spectrum = cfg.turbulence_spectrum;
else
    p.turbulence_spectrum = 'nikishov';
end
if ~isfield(p,'subharmonic_levels')
    p.subharmonic_levels = 0;
end

summary = struct();
configHash = fileHash(configFile);
fieldHash = fileHash(npzFile);
hasProvenance = false;
if isfile(resultFile)
    summary = readJson(resultFile);
    assert(strcmp(summary.status,'complete'),'Python 仿真尚未完成。');
    if isfield(summary,'config_sha256') && isfield(summary,'output_sha256') ...
            && isfield(summary.output_sha256,'fields_npz')
        assert(strcmp(configHash,summary.config_sha256) && ...
            strcmp(fieldHash,summary.output_sha256.fields_npz), ...
            'config.json 或 fields.npz 与原 Python 结果的 SHA256 不一致。');
        hasProvenance = true;
    end
end

% 检查归档条目再展开，限定为单层 .npy 文件，累计最多 2 GiB。
names = archiveMembers(npzFile);
scratch = tempname(tempdir);
mkdir(scratch);
cleaner = onCleanup(@() cleanScratch(scratch,names)); %#ok<NASGU>
unzip(npzFile,scratch);
get = @(name) readNpy(fullfile(scratch,name+".npy"));
time = get("times_s");
time = time(:);
frames = numel(time);
assert(frames >= 1 && frames <= 1000 && all(isfinite(time)) && all(diff(time)>0), ...
    '归档的时间轴无效。');
edges = get("edges_m");
edges = edges(:).';
n = p.grid;
dx = p.window_m/n;
assert(isscalar(n) && n >= 4 && n <= 576 && mod(n,2) == 0 && ...
    numel(edges)==n+1 && all(isfinite(edges)) && ...
    max(abs(diff(edges)-dx)) <= 1e-12, '归档的像素边界与配置不一致。');
centers = (edges(1:end-1)+edges(2:end))/2;
radii = p.main_radius_m;
if p.dual
    radii(2) = p.comparison_radius_m;
end
m = numel(radii);
waveSeeds = reshape(get("wave_seeds"),1,[]);
assert(~isempty(waveSeeds) && numel(waveSeeds)<=8 && ...
    all(isfinite(waveSeeds) & waveSeeds>=0 & waveSeeds==floor(waveSeeds)) && ...
    numel(unique(waveSeeds))==numel(waveSeeds),'归档的波动随机种子无效。');
mcSeeds = get("mc_seeds");
p.frames = frames;
p.wave_count = numel(waveSeeds);
if isfield(summary,'subharmonic_levels')
    p.subharmonic_levels = summary.subharmonic_levels;
end

factor = get("factor");
assert(isscalar(factor) && isfinite(factor) && factor>=0,'归档的弹道缩放无效。');
extinction = factor/(p.input_w/0.001);
scatter = get("scatter_power_w");
circles = get("scatter_mc_circle_w");
assert(isequal(size(scatter),[n,n]) && all(isfinite(scatter) & scatter>=0,'all') && ...
    size(circles,2)==m && all(isfinite(circles) & circles>=0,'all'), ...
    '归档的散射功率字段无效。');
disk = mean(circles,1);
half = halfMap(scatter);
se = get("se_native_w");
halfSe = get("se_half_w");
assert(isequal(size(se),[n n]) && isequal(size(halfSe),size(half)), ...
    '归档的散射误差地图尺寸不匹配。');
mapSamples = get("scatter_seed_power_w");
windowBySeed = reshape(sum(mapSamples,[2 3]),[],1);
estimator = 'disabled';
if isempty(mcSeeds)
    circles = zeros(0,m);
    windowBySeed = zeros(0,1);
elseif p.nee
    estimator = 'mixed_nee_cone_phase_full_pdf';
else
    estimator = 'analog_mc';
end
s = struct('map_w',scatter,'map_half_w',half,'map_se_w',se,'map_half_se_w',halfSe, ...
    'relative_l2_se',relativeSE(scatter,se),'relative_half_l2_se',relativeSE(half,halfSe), ...
    'edges_m',edges,'centers_m',centers,'aperture_w',disk,'aperture_by_seed_w',circles, ...
    'window_by_seed_w',windowBySeed,'seed_ids',mcSeeds(:),'sphere',[], ...
    'ledger',[],'image_estimator',estimator);

waves = cell(1,numel(waveSeeds));
series = cell(size(waves));
for i = 1:numel(waveSeeds)
    seed = waveSeeds(i);
    seedName = string(sprintf('%.0f',seed));
    raw = get("wave_native_"+seedName+"_w");
    assert(size(raw,2)==n && size(raw,3)==n && ismember(size(raw,1),[1,frames]) && ...
        all(isfinite(raw) & raw>=0,'all'),'归档的波动光斑尺寸或功率无效。');
    raw = permute(raw,[2 3 1]);
    horizontal = (raw+circshift(raw,-1,2))/2;
    aligned = (horizontal+circshift(horizontal,-1,1))/2*factor;
    if size(aligned,3)==1 && frames>1
        aligned = repmat(aligned,1,1,frames);
    end
    ballistic = get("ballistic_"+seedName+"_w");
    joint = get("joint_"+seedName+"_w");
    xy = get("centroid_"+seedName+"_m");
    width = get("width_"+seedName+"_m");
    assert(isequal(size(ballistic),[frames,m]) && isequal(size(joint),[frames,m]) ...
        && isequal(size(xy),[frames,2]) && isequal(size(width),[frames,2]) ...
        && all(isfinite(joint) & joint>=0,'all') && all(isfinite(ballistic) & ballistic>=0,'all') ...
        && all(isfinite(xy),'all') && all(isfinite(width) & width>=0,'all'), ...
        '归档的时序功率或光斑统计不完整。');
    data = table(repmat(seed,frames,1),(0:frames-1)',time,xy(:,1),xy(:,2),width(:,1),width(:,2), ...
        'VariableNames',{'seed','frame','time_s','center_x_m','center_y_m','width_x_m','width_y_m'});
    for a = 1:m
        data.("aperture"+a+"_ballistic_w") = ballistic(:,a);
        data.("aperture"+a+"_scatter_w") = repmat(disk(a),frames,1);
        data.("aperture"+a+"_joint_w") = joint(:,a);
    end
    meanPower = mean(joint,1);
    sd = std(joint-joint(1,:),1,1);
    si = zeros(size(meanPower));
    keep = meanPower>0;
    si(keep) = (sd(keep)./meanPower(keep)).^2;
    series{i} = struct('seed',seed,'mean_w',meanPower,'sd_w',sd,'scintillation',si, ...
        'centroid_rms_m',sqrt(mean(sum((xy-mean(xy,1)).^2,2))), ...
        'mean_width_m',mean(width,1),'max_unattenuated_power_error_rel', ...
        max(abs(sum(raw,[1,2])/0.001-1),[],'all'));
    waves{i} = struct('ballistic_map_w',aligned,'metrics',data);
end
waveRadius = p.waist_m*hypot(1,p.distance_m/(pi*p.water_index*p.waist_m^2/p.wavelength_m));
analytic = p.input_w*extinction*(-expm1(-2*(radii/waveRadius).^2));
spectrum = [];
if isfield(summary,'turbulence_spectrum_parameters')
    spectrum = summary.turbulence_spectrum_parameters;
end
softwareVersion = '';
if isfield(summary,'software_version')
    softwareVersion = summary.software_version;
elseif isfield(cfg,'version')
    softwareVersion = cfg.version;
end
provenance = struct('folder',char(folder),'config_sha256',configHash, ...
    'fields_sha256',fieldHash,'matched_original_hashes',hasProvenance,'software_version',softwareVersion);
r = struct('parameters',p,'aperture_radii_m',radii,'time_s',time,'x_m',centers,'edges_m',edges, ...
    'extinction_factor',extinction,'scattering',s,'gaussian_radius_m',waveRadius, ...
    'analytic_ballistic_w',analytic,'wave_seeds',waveSeeds,'active_spectrum_parameters',spectrum, ...
    'series',{series},'waves',{waves},'imported_python',provenance);
end

function value = readJson(file)
value = jsondecode(fileread(file,Encoding="UTF-8"));
end

function hex = fileHash(file)
stream = fopen(file,'rb');
assert(stream>=0,'无法读取归档文件。');
cleaner = onCleanup(@() fclose(stream)); %#ok<NASGU>
digest = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(stream)
    bytes = fread(stream,2^20,'*int8');
    if ~isempty(bytes)
        digest.update(bytes);
    end
end
hex = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

function names = archiveMembers(file)
archive = java.util.zip.ZipFile(char(file));
cleaner = onCleanup(@() archive.close()); %#ok<NASGU>
entries = archive.entries();
names = strings(0,1);
bytes = 0;
while entries.hasMoreElements()
    member = entries.nextElement();
    name = string(member.getName());
    assert(~isempty(regexp(name,'^[A-Za-z0-9_]+\.npy$','once')) && ~ismember(name,names), ...
        'NPZ 包含不支持或重复的条目名称。');
    assert(member.getSize()>=0,'NPZ 条目长度未知。');
    bytes = bytes + double(member.getSize());
    assert(bytes<=2*1024^3 && numel(names)<160,'NPZ 归档超出读取范围。');
    names(end+1,1) = name;
end
end

function cleanScratch(folder,names)
for k = 1:numel(names)
    file = fullfile(folder,names(k));
    if isfile(file)
        delete(file);
    end
end
if isfolder(folder)
    rmdir(folder);
end
end

function a = readNpy(file)
stream = fopen(file,'rb','ieee-le');
assert(stream>=0,'NPZ 缺少字段 %s。',file);
cleaner = onCleanup(@() fclose(stream)); %#ok<NASGU>
magic = fread(stream,6,'*uint8').';
assert(isequal(magic,uint8([147,double('NUMPY')])),'无效的 NPY 文件。');
version = fread(stream,2,'*uint8');
assert(numel(version)==2 && ismember(version(1),[1,2,3]),'未支持的 NPY 版本。');
if version(1)==1
    len = fread(stream,1,'uint16');
else
    len = fread(stream,1,'uint32');
end
assert(isscalar(len) && len<=65536,'无效的 NPY 头长度。');
header = char(fread(stream,len,'*uint8').');
dtype = regexp(header,"'descr'\s*:\s*'([<>=|][fiu][1248])'",'tokens','once');
shape = regexp(header,"'shape'\s*:\s*\(([\d,\s]*)\)",'tokens','once');
order = regexp(header,"'fortran_order'\s*:\s*(False|True)",'tokens','once');
assert(~isempty(dtype) && ~isempty(shape) && ~isempty(order),'仅支持普通数值 NPY 数组。');
dims = str2double(regexp(shape{1},'\d+','match'));
dtype = char(dtype{1});
lengthBytes = str2double(dtype(3));
assert(numel(dims)<=3 && all(isfinite(dims)) && prod(dims)*lengthBytes<=2*1024^3, ...
    '不支持 NPY 数组的维度或字节数。');
switch dtype(2)
    case 'f'
        assert(ismember(lengthBytes,[4,8]),'不支持此 NPY 浮点类型。');
        if lengthBytes==8
            precision = 'double';
        else
            precision = 'single';
        end
    case 'i'
        precision = sprintf('int%d',8*lengthBytes);
    case 'u'
        precision = sprintf('uint%d',8*lengthBytes);
end
endian = 'ieee-le';
if dtype(1)=='>'
    endian = 'ieee-be';
end
a = fread(stream,prod(dims),precision,0,endian);
assert(numel(a)==prod(dims) && isempty(fread(stream,1,'*uint8')),'NPY 数组字节数不符。');
if numel(dims)<2
    return
end
if strcmp(order{1},'True')
    a = reshape(a,dims);
else
    a = permute(reshape(a,fliplr(dims)),numel(dims):-1:1);
end
end

function half = halfMap(a)
half = a(1:2:end,1:2:end) + a(2:2:end,1:2:end) ...
     + a(1:2:end,2:2:end) + a(2:2:end,2:2:end);
end

function e = relativeSE(map,se)
if any(isnan(se),'all')
    e = NaN;
elseif any(map,'all')
    e = norm(se,'fro')/norm(map,'fro');
else
    e = 0;
end
end

function runs = read6F(folder,level,seedSelection)
% 第 6F 阶段正式归档使用另一个配置和逐种子格式。
configFile = fullfile(folder,'config_input.json');
c = readJson(configFile);
completion = readJson(fullfile(folder,'provenance.json'));
assert(strcmp(completion.status,'complete') && isequal(c.levels(:).',[0 3 6]), ...
    '第 6F 阶段归档尚未完成或子谐波级数不对应。');
manifest = readJson(fullfile(folder,'delivery_sha256.json'));
cfgHash = verify6F(folder,'config_input.json',manifest);
levels = reshape(c.levels,1,[]);
waveSeeds = reshape(c.wave_seeds,1,[]);
if nargin==3
    assert(ismember(level,levels) && ismember(seedSelection,waveSeeds),'级数或种子不在所选的 6F 归档内。');
    levels = level;
    waveSeeds = seedSelection;
end
bgName = '共同散射背景.npz';
bgHash = verify6F(folder,bgName,manifest);
scratch = tempname(tempdir);
names = archiveMembers(fullfile(folder,bgName));
mkdir(scratch);
bkgCleanup = onCleanup(@() cleanScratch(scratch,names));
unzip(fullfile(folder,bgName),scratch);
get = @(name) readNpy(fullfile(scratch,name+".npy"));
n = c.native_grid;
assert(n == 288 && c.comparison_grid == 144,'不支持此第 6F 阶段的网格。');
edges = reshape(get("edges_288_m"),1,[]);
mapSamples = get("a005_power_288_w");
map = reshape(mean(mapSamples,1),n,n);
half = halfMap(map);
se = get("a005_se_288_w");
halfSe = get("a005_se_144_w");
center = (edges(1:end-1)+edges(2:end))/2;
mcSeeds = get("mc_seeds");
% 与新工作台一致，主孔径在第一列。研究归档按半径升序。
radii = reshape(c.aperture_radii_m,1,[]);
assert(isequal(radii,[0.00055,0.003]),'第 6F 阶段归档的孔径无法对应。');
columns = [2,1];
radii = radii(columns);
circles = get("a005_circle_scattered_power_w");
circles = circles(:,columns);
disk = mean(circles,1);
s = struct('map_w',map,'map_half_w',half,'map_se_w',se,'map_half_se_w',halfSe, ...
    'relative_l2_se',relativeSE(map,se),'relative_half_l2_se',relativeSE(half,halfSe), ...
    'edges_m',edges,'centers_m',center,'aperture_w',disk,'aperture_by_seed_w',circles, ...
    'window_by_seed_w',reshape(sum(mapSamples,[2 3]),[],1),'seed_ids',mcSeeds(:), ...
    'sphere',[],'ledger',[],'image_estimator','mixed_nee_cone_phase_full_pdf');
clear bkgCleanup mapSamples

p = uwld_defaults();
p.halo_motion = 'fixed';
p.truth_reference = 'joint';
p.distance_m = c.distance_m;
p.wavelength_m = c.wavelength_m;
p.waist_m = c.waist_radius_m;
p.water_index = c.water_index;
p.input_w = c.input_power_w;
p.window_m = c.window_m;
p.grid = n;
p.layers = c.layers;
p.frames = c.frames;
p.fps = 1/c.dt_s;
p.absorption = c.a_m_inv;
p.scattering = c.b_m_inv;
p.main_radius_m = radii(1);
p.comparison_radius_m = radii(2);
p.fov_deg = c.fov_half_angle_deg;
p.diameter_m = c.particle_diameter_m;
p.packets = c.high_level_packets;
p.wave_seed = waveSeeds(1);
p.wave_count = numel(waveSeeds);
p.mc_seed = mcSeeds(1);
p.mc_count = numel(mcSeeds);
p.directions = 256; % 原正式 6C 的 K_window。
assert(n^2*p.frames*p.wave_count*numel(levels)*8<=2*1024^3,'第 6F 阶段光斑阵列过大。');
extinction = exp(-(p.absorption+p.scattering)*p.distance_m);
beamRadius = p.waist_m*hypot(1,p.distance_m/(pi*p.water_index*p.waist_m^2/p.wavelength_m));
analytic = p.input_w*extinction*(-expm1(-2*(radii/beamRadius).^2));
runs = cell(1,numel(levels));
for j = 1:numel(levels)
    p.subharmonic_levels = levels(j);
    waves = cell(1,p.wave_count);
    series = cell(size(waves));
    hashes = cell(1,p.wave_count);
    time = (0:p.frames-1)'*c.dt_s;
    for i = 1:numel(waveSeeds)
        seed = waveSeeds(i);
        name = sprintf('L%d/seed%d.npz',levels(j),seed);
        hashes{i} = verify6F(folder,name,manifest);
        [waves{i},series{i}] = read6FSeries(fullfile(folder,name),p,seed,time,s,n,columns,extinction);
    end
    provenance = struct('folder',char(folder),'config_sha256',cfgHash, ...
        'fields_sha256',{hashes},'scatter_sha256',bgHash, ...
        'matched_original_hashes',true,'software_version','研究归档 6F');
    runs{j} = struct('parameters',p,'aperture_radii_m',radii,'time_s',time,'x_m',center, ...
        'edges_m',edges,'extinction_factor',extinction,'scattering',s,'gaussian_radius_m',beamRadius, ...
        'analytic_ballistic_w',analytic,'wave_seeds',waveSeeds,'active_spectrum_parameters',[], ...
        'series',{series},'waves',{waves},'imported_python',provenance);
end
end

function hash = verify6F(folder,name,manifest)
wanted = "/" + string(name);
archived = replace(string({manifest.files.path}),"\","/");
match = find(endsWith(archived,wanted));
assert(isscalar(match),'第 6F 阶段归档的校验清单中找不到 %s。',name);
file = fullfile(folder,name);
hash = fileHash(file);
assert(strcmp(hash,manifest.files(match).sha256),'第 6F 阶段归档的 SHA256 不一致：%s。',name);
end

function [wave,series] = read6FSeries(file,p,seed,time,s,n,columns,extinction)
scratch = tempname(tempdir);
names = archiveMembers(file);
mkdir(scratch);
cleaner = onCleanup(@() cleanScratch(scratch,names)); %#ok<NASGU>
unzip(file,scratch);
get = @(name) readNpy(fullfile(scratch,name+".npy"));
assert(get("seed")==seed && get("level")==p.subharmonic_levels && ...
    max(abs(get("time_s")-time))<=1e-12 && isequal(reshape(get("edges_288_m"),1,[]),s.edges_m), ...
    '第 6F 阶段的光斑元信息不一致。');
archived = get("joint_288_w");
assert(isequal(size(archived),[p.frames n n]) && all(isfinite(archived) & archived>=0,'all'), ...
    '第 6F 阶段的联合光斑无效。');
ballisticMap = permute(archived,[2 3 1]) - s.map_w;
assert(min(ballisticMap,[],'all')>=-8*eps(max(s.map_w,[],'all')), ...
    '第 6F 阶段联合光斑与静态散射背景不一致。');
ballisticMap = max(ballisticMap,0); % 消除分量相减时至多数个 ULP 的负数。
xy = get("centroid_288_m");
width = get("width_288_m");
ballistic = get("ballistic_circle_w");
joint = get("joint_circle_w");
ballistic = ballistic(:,columns);
joint = joint(:,columns);
assert(max(abs(joint-ballistic-s.aperture_w),[],'all')<1e-14, ...
    '第 6F 阶段圆孔功率与静态散射数据不一致。');
data = table(repmat(seed,p.frames,1),(0:p.frames-1)',time, ...
    xy(:,1),xy(:,2),width(:,1),width(:,2), ...
    'VariableNames',{'seed','frame','time_s','center_x_m','center_y_m','width_x_m','width_y_m'});
for a = 1:2
    data.("aperture"+a+"_ballistic_w") = ballistic(:,a);
    data.("aperture"+a+"_scatter_w") = repmat(s.aperture_w(a),p.frames,1);
    data.("aperture"+a+"_joint_w") = joint(:,a);
end
meanPower = mean(joint,1);
sd = std(joint-joint(1,:),1,1);
series = struct('seed',seed,'mean_w',meanPower,'sd_w',sd,'scintillation',(sd./meanPower).^2, ...
    'centroid_rms_m',sqrt(mean(sum((xy-mean(xy,1)).^2,2))),'mean_width_m',mean(width,1), ...
    'max_unattenuated_power_error_rel',max(abs(sum(ballisticMap,[1 2])/(extinction*p.input_w)-1),[],'all'));
wave = struct('ballistic_map_w',ballisticMap,'metrics',data);
end

