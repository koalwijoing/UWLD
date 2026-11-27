function destination = uwld_build_dataset(sourceFolder,labelCsv,destination)
% Build UWLD-Sim-v0.1 from the 6F archive; camera images are generated in MATLAB.
% No arguments uses the local project paths. An existing release is preserved.
root = fileparts(mfilename('fullpath'));
if nargin<1 || isempty(sourceFolder)
    sourceFolder = 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j';
end
if nargin<2 || isempty(labelCsv)
    labelCsv = 'E:/UWOC/光斑预处理质心检测/6F光斑定位基线/results/仿真质心标签.csv';
end
if nargin<3 || isempty(destination)
    destination = fullfile(root,'数据集','UWLD-Sim-v0.1');
end
assert(~isfolder(destination) && ~isfile(destination), ...
    '版本目录已经存在。要重新生成，请选择一个新的目标目录。')
sourceConfig = read_json(fullfile(sourceFolder,'config_input.json'));
levels = [0 3 6];
seeds = 638000:638004;
assert(isequal(sourceConfig.levels(:)',levels) && isequal(sourceConfig.wave_seeds(:)',seeds) && ...
    sourceConfig.frames==100 && sourceConfig.comparison_grid==144,'输入不符合 6F 正式归档规格。')
seedSplit = ["train";"train";"train";"validation";"test"];
splits = table(seeds',seedSplit,'VariableNames',{'wave_seed','split'});
reference = readtable(labelCsv,'VariableNamingRule','preserve','Encoding','UTF-8');
assert(height(reference)==1500,'原始质心标签的帧数不一致。')
labelHash = hash_file(labelCsv);
assert(strcmp(labelHash,'52fc0173358c88e3ffe47a3d2dc732eacbab2fb20e5c74ab826cc27092cf967f'), ...
    '原始 6F 质心 CSV 与冻结指纹不同。')
doseNames = ["high","medium","low"];
gain = [5e9 5e8 5e7];
cameraSettings = struct('dose_order',{cellstr(doseNames)},'gain_e_per_w',gain, ...
    'background_e_per_pixel',12,'gaussian_read_noise_sd_e',4,'noise_seed',650671);
outputParent = fileparts(destination);
if isempty(outputParent), outputParent=pwd; end
if ~isfolder(outputParent), mkdir(outputParent); end
staging = tempname(outputParent);
mkdir(staging);
mkdir(fullfile(staging,'sequences'));
% Retain a partial build separately if MATLAB is interrupted before publication.
fprintf('读取已经核对 SHA256 的 6F 物理归档。\n');
runs = uwld_import_python(sourceFolder);
n = 144;
F = 100;
cleanTables = cell(15,1);
observationTables = cell(15,3);
sourceHashes = strings(15,1);
maxErr = zeros(1,4); % position m, image coords px, mass W, float32 camera rounding e
tolerances = [1e-12,1e-8,1e-15];
for mode = 1:3
    r = runs{mode};
    assert(r.imported_python.matched_original_hashes,'6F 输入文件指纹核验失败。');
    x_m = (r.x_m(1:2:end)+r.x_m(2:2:end))/2;
    y_m = fliplr(x_m);
    pitch = mean(diff(x_m));
    for s=1:5
        k=(mode-1)*5+s;
        level=levels(mode);
        seed=seeds(s);
        sequence = sprintf('L%d_seed%d',level,seed);
        filename = string("sequences/"+sequence+".mat");
        label = sortrows(reference(reference.level==level & reference.wave_seed==seed,:),'frame');
        f0=(0:F-1)';
        time_s = r.time_s(:);
        assert(isequal(label.frame,f0) && max(abs(label.time_s-time_s))<1e-12,'帧序或时刻不符。')
        observation_ids = strings(F,3);
        clean_w = zeros(n,n,F);
        camera_e = zeros(n,n,F,3,'single');
        truth_xy_m = zeros(F,2);
        truth_col_row0 = zeros(F,2);
        sum_w = zeros(F,1);
        dose = doseNames;
        for f=1:F
            native = r.waves{s}.ballistic_map_w(:,:,f)+r.scattering.map_w;
            clean = native(1:2:end,1:2:end)+native(2:2:end,1:2:end)+ ...
                native(1:2:end,2:2:end)+native(2:2:end,2:2:end);
            clean_w(:,:,f) = flipud(clean);
            sum_w(f) = sum(clean,'all');
            truth_xy_m(f,:) = [sum(clean,1)*x_m',sum(clean,2)'*x_m']/sum_w(f);
            truth_col_row0(f,:) = [(truth_xy_m(f,1)-x_m(1))/pitch,(y_m(1)-truth_xy_m(f,2))/pitch];
            for d=1:3
                config = struct('dose',doseNames(d),'level',level,'seed',seed, ...
                    'noise_seed',cameraSettings.noise_seed,'gain_e_per_w',gain(d), ...
                    'background_e_per_pixel',cameraSettings.background_e_per_pixel, ...
                    'gaussian_read_noise_sd_e',cameraSettings.gaussian_read_noise_sd_e);
                observation = uwld_localize(clean,x_m,config,f);
                recorded = single(flipud(observation.image_e));
                assert(all(isfinite(recorded),'all'),'相机观测出现无穷值或 NaN。')
                maxErr(4) = max(maxErr(4),max(abs(double(recorded)-flipud(observation.image_e)),[],'all'));
                camera_e(:,:,f,d) = recorded;
                observation_ids(f,d) = sprintf('%s_f%03d_%s',sequence,f-1,doseNames(d));
            end
        end
        error_m = max(abs(truth_xy_m-[label.label_x_m,label.label_y_m]),[],'all');
        error_px = max(abs(truth_col_row0-[label.label_col_zero_based,n-1-label.label_row_zero_based]),[],'all');
        error_w = max(abs(sum_w-label.window_power_w));
        assert(all([error_m,error_px,error_w]<=tolerances),'与原始 144 网格质心或功率不一致。')
        maxErr(1:3) = max(maxErr(1:3),[error_m,error_px,error_w]);
        sequence_info = struct('release','UWLD-Sim-v0.1','level',level,'wave_seed',seed, ...
            'split',char(seedSplit(s)),'source_sha256',r.imported_python.fields_sha256{s}, ...
            'scatter_source_sha256',r.imported_python.scatter_sha256,'pixel_pitch_m',pitch);
        sourceHashes(k) = string(sequence_info.source_sha256);
        outfile=fullfile(staging,filename);
        save(outfile,'clean_w','camera_e','x_m','y_m','time_s','dose','truth_xy_m', ...
            'truth_col_row0','sequence_info','cameraSettings','-v7.3','-nocompression');
        saved = matfile(outfile);
        assert(isequal(size(saved,'clean_w'),[n n F]) && isequal(size(saved,'camera_e'),[n n F 3]) && ...
            isequal(saved.clean_w(:,:,F),clean_w(:,:,F)) && ...
            isequal(saved.camera_e(:,:,1,1),camera_e(:,:,1,1)) && ...
            isequal(saved.truth_col_row0,truth_col_row0),'MAT 文件读回复核失败。')
        frame_id = compose(sequence+"_f%03d",f0);
        labels = table(frame_id,repmat(seedSplit(s),F,1),repmat(level,F,1),repmat(seed,F,1),f0, ...
            time_s,repmat(filename,F,1),f0+1,truth_xy_m(:,1),truth_xy_m(:,2),truth_col_row0(:,1), ...
            truth_col_row0(:,2),(n-1)-truth_col_row0(:,2),sum_w, ...
            'VariableNames',{'frame_id','split','level','wave_seed','frame0','time_s','mat_file', ...
            'mat_frame1','truth_x_m','truth_y_m','truth_col0','truth_row0','source_row_y_up0','window_power_w'});
        cleanTables{k}=labels;
        for d=1:3
            rows = labels(:,{'frame_id','split','level','wave_seed','frame0','time_s','mat_file', ...
                'mat_frame1','truth_x_m','truth_y_m','truth_col0','truth_row0'});
            rows.observation_id = observation_ids(:,d);
            rows.dose = repmat(doseNames(d),F,1);
            rows.mat_dose1 = repmat(d,F,1);
            rows.gain_e_per_w = repmat(gain(d),F,1);
            observationTables{k,d}=rows;
        end
        fprintf('完成第 %d/15 条序列 %s\n',k,sequence);
    end
    runs{mode}=[];
end

labels = vertcat(cleanTables{:});
observations = vertcat(observationTables{:});
assert(height(labels)==1500 && numel(unique(labels.frame_id))==1500 && ...
    height(observations)==4500 && numel(unique(observations.observation_id))==4500);
for s=1:5
    assert(isequal(unique(observations.split(observations.wave_seed==seeds(s))),seedSplit(s)));
end
writetable(labels,fullfile(staging,'labels.csv'),'Encoding','UTF-8');
writetable(observations,fullfile(staging,'manifest.csv'),'Encoding','UTF-8');
writetable(splits,fullfile(staging,'splits.csv'),'Encoding','UTF-8');
writetable(table(repelem(levels(:),5),repmat(seeds(:),3,1),sourceHashes, ...
    'VariableNames',{'level','wave_seed','source_phase_and_scattering_npz_sha256'}), ...
    fullfile(staging,'sequence_sources.csv'),'Encoding','UTF-8');
meta = struct('release','UWLD-Sim-v0.1','data_type','simulated','source_folder',sourceFolder, ...
    'source_label_csv',labelCsv,'source_label_sha256',labelHash,'source_config',sourceConfig, ...
    'imported_config_sha256',r.imported_python.config_sha256,'scatter_sha256',r.imported_python.scatter_sha256, ...
    'camera',cameraSettings,'matlab_release',version('-release'),'matlab_version',version, ...
    'builder_sha256',hash_file(which(mfilename)),'importer_sha256',hash_file(which('uwld_import_python')), ...
    'camera_sha256',hash_file(which('uwld_localize')), ...
    'source_label_convention','6F full-window clean intensity centroid', ...
    'sequence_sources','sequence_sources.csv','independent_split_unit','paired wave seed', ...
    'shared_condition','all splits share the same ensemble-mean static scattered field and optical geometry');
checks = struct('label_count',height(labels),'observation_count',height(observations), ...
    'split_order',{{'train','validation','test'}},'frame_counts',[900 300 300], ...
    'observation_counts',[2700 900 900],'sequence_count',15, ...
    'max_error_source_centroid_m',maxErr(1),'max_error_source_pixel_coordinate',maxErr(2), ...
    'max_error_source_window_power_w',maxErr(3),'max_camera_float32_roundoff_e',maxErr(4), ...
    'tolerances_m_px_w',tolerances,'per_sequence_readback','clean last frame, high-dose first frame, all xy pixel labels', ...
    'all_source_hashes_checked',true,'all_observations_finite',true);
write_json(fullfile(staging,'metadata.json'),meta);
write_json(fullfile(staging,'validation.json'),checks);
write_readme(fullfile(staging,'README.md'));
files=dir(fullfile(staging,'**','*'));
files=files(~[files.isdir]);
paths=strings(numel(files),1); bytes=zeros(numel(files),1); hashes=paths;
for k=1:numel(files)
    path=fullfile(files(k).folder,files(k).name);
    paths(k)=replace(extractAfter(string(path),strlength(string(staging))+1),'\','/');
    bytes(k)=files(k).bytes;
    hashes(k)=hash_file(path);
end
writetable(table(paths,bytes,hashes,'VariableNames',{'file','bytes','sha256'}), ...
    fullfile(staging,'SHA256.csv'),'Encoding','UTF-8');
assert(~isfolder(destination),'目标版本已被其他构建占用。')
[ok,msg]=movefile(staging,destination);
assert(ok,'%s',msg);
fprintf('数据集已发布到 %s\n',destination);
end

function obj = read_json(file)
obj = jsondecode(fileread(file,Encoding="UTF-8"));
end

function write_json(file,obj)
writelines(string(jsonencode(obj,'PrettyPrint',true)),file,Encoding='UTF-8');
end

function digest = hash_file(file)
fid=fopen(file,'rb');
assert(fid>=0,'不能读取文件 %s。',file)
closer=onCleanup(@()fclose(fid)); %#ok<NASGU>
algorithm=java.security.MessageDigest.getInstance('SHA-256');
while ~feof(fid)
    block=fread(fid,2^20,'*int8');
    if ~isempty(block), algorithm.update(block); end
end
digest=lower(reshape(dec2hex(typecast(algorithm.digest(),'uint8'),2).',1,[]));
end

function write_readme(file)
lines = [
    "# UWLD-Sim v0.1 模拟光斑质心数据集"
    ""
    "本版本使用 5 m 和 532 nm 的 6F 归档。图像用于模拟单光斑的能量质心定位。每条序列包含 100 帧、25 帧/秒、144×144 像素，窗口宽 24 mm。15 条序列共有 1500 个无噪光斑和 4500 个相机观测。"
    ""
    "## 在 MATLAB 里查看一帧"
    ""
    "进入本目录，在 MATLAB 的“当前文件夹”中双击 sequences 下任一 MAT 文件即可查看变量。也可以在本目录运行以下示例。"
    ""
    "~~~matlab"
    "d = matfile(fullfile('sequences','L6_seed638004.mat'));"
    "f = 50; dose = 2;"
    "imagesc(d.camera_e(:,:,f,dose)); axis image; colormap gray; colorbar"
    "xy = d.truth_col_row0(f,:); hold on; plot(xy(1)+1,xy(2)+1,'r+');"
    "~~~"
    ""
    "## 文件和坐标"
    ""
    "| 文件或变量 | 含义 |"
    "| --- | --- |"
    "| labels.csv | 每个干净光斑一行，包含参考质心、坐标、功率及 MAT 索引 |"
    "| manifest.csv | 每个信号档、每帧一行。mat_frame1 和 mat_dose1 是 MATLAB 的一基索引 |"
    "| splits.csv | 同一波动种子的三种子谐波、全部时刻和观测始终属于同一集合 |"
    "| clean_w | 144×144×100，无噪联合场每像素光功率，double，单位 W |"
    "| camera_e | 144×144×100×3，电子数等效读数，single。三个档依次为 high、medium、low。高斯读出噪声允许负值 |"
    "| truth_xy_m、truth_col_row0 | 各帧的二维物理质心和零起点连续图像坐标 |"
    "| metadata.json、sequence_sources.csv、validation.json、SHA256.csv | 物理参数、算法版本、输入指纹、数值验证及发布文件的 SHA256 |"
    ""
    "MAT 图像从左上角开始计行，向右为物理 +x，向下为物理 −y。x_m 单调递增，y_m 单调递减。参考标签为未加噪声的整幅光强加权质心。与 6F 的向上行坐标换算为 row0 = 143 − source_row_y_up0。在 MATLAB 图上叠加时，行和列各加 1。"
    ""
    "## 划分和使用范围"
    ""
    "638000、638001、638002 用于训练，共 900 帧。638003 用于验证，638004 用于测试，各 300 帧。所有集合共用一幅静态散射平均背景和相同的几何、水体参数。该划分适于比较指定几何、同一散射光晕下不同波动实现的定位效果；验证和测试各只有一个独立波动种子。"
    ""
    "物理光斑使用 6F 的动态弹道光和固定散射背景，288 网格按 2×2 像素求和降到 144。相机观测由原始 MATLAB 版 uwld_localize 生成。每像素信号期望为 g P + 12，先按泊松分布计数，再加标准差 4 个电子的高斯噪声，三档 g 分别为 5×10⁹、5×10⁸、5×10⁷ e/W。种子与帧编号、信号档确定随机子流。同一波动种子、帧号和剂量的三个子谐波工况共享读出噪声，散粒噪声各自抽取。带噪数组保留 single 精度；具体舍入误差见 validation.json。"
    ""
    "标签范围为整窗单光斑质心。真实水体采集、实际相机标定和人工分割掩码属于后续版本。发布文件的 SHA256 覆盖除清单自身外的全部文件。"
];
writelines(lines,file,Encoding='UTF-8');
end
