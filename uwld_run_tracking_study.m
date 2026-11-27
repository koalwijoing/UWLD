function folder = uwld_run_tracking_study(source)
% 在 6F 同一批光斑上重放三种孔径控制，计算示例 OOK 条件误码率。
root = fileparts(mfilename('fullpath'));
if nargin==0
    source = "E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j";
end
projectFiles = {'uwld_run_tracking_study.m','uwld_study_report.m','uwld_import_python.m', ...
    'uwld_tracking.m','uwld_localize.m','uwld_ook.m'};
sourceVersions = cellfun(@(name) struct('file',name,'sha256',file_sha256(fullfile(root,name))), ...
    projectFiles,'UniformOutput',false);
dose = "medium";
detector = struct('responsivity_a_w',0.3,'coupling',0.8,'sigma_a',2e-6);
fprintf('Reading and verifying 6F archive...\n');
runs = uwld_import_python(source);
assert(iscell(runs) && numel(runs)==3,'此对照需要 6F 的 0、3、6 级完整归档。');
expectedLevels = [0,3,6];
expectedSeeds = 638000:638004;
rowBlocks = cell(numel(expectedSeeds),numel(expectedLevels));
summaryBlocks = cell(size(rowBlocks));
configuration = cell(size(expectedLevels));
for k = 1:numel(expectedLevels)
    r = runs{k};
    assert(r.parameters.subharmonic_levels==expectedLevels(k) && ...
        isequal(reshape(r.wave_seeds,1,[]),expectedSeeds) && numel(r.time_s)==100 && ...
        max(abs(diff(r.time_s)-0.04))<=1e-12 && ...
        max(abs(sort(r.aperture_radii_m(:))-[0.00055;0.003]))<=1e-12 && ...
        abs(r.parameters.input_w-0.001)<=1e-12 && abs(r.parameters.distance_m-5)<=1e-12, ...
        '归档工况、时间轴或种子与 5 m 配对协议不一致。');
    assert(isequal(r.scattering.map_w,runs{1}.scattering.map_w), ...
        '三个子谐波级数必须共用同一散射背景。');
    for j = 1:numel(expectedSeeds)
        tracked = uwld_tracking(r,j,dose);
        ook = uwld_ook(tracked.rows,r.parameters.input_w,detector);
        rowBlocks{j,k} = ook.rows;
        summaryBlocks{j,k} = innerjoin(tracked.summary,ook.summary, ...
            'Keys',{'level','seed','radius_m','method'});
        fprintf('L%d seed %d complete.\n',expectedLevels(k),expectedSeeds(j));
    end
    configuration{k} = struct('physical_parameters',r.parameters, ...
        'archive_hashes',r.imported_python,'aperture_radii_m',r.aperture_radii_m, ...
        'native_halo_l2_relative_se',r.scattering.relative_l2_se, ...
        'half_grid_halo_l2_relative_se',r.scattering.relative_half_l2_se);
end
rows = sortrows(vertcat(rowBlocks{:}),{'level','seed','frame','radius_m','method'});
seq = sortrows(vertcat(summaryBlocks{:}),{'level','seed','radius_m','method'});
assert(height(rows)==9000 && height(seq)==90 && all(seq.n_frames==seq.frames_used & seq.n_frames>0), ...
    '跟踪与通信的配对样本数量不一致。');
baseline = ook.baseline;
clear runs r tracked ook

results = fullfile(root,'结果');
if ~isfolder(results)
    mkdir(results);
end
stamp = string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS'));
[~,uniqueId] = fileparts(tempname(results));
folder = fullfile(results,"跟踪与OOK_"+stamp+"_"+string(uniqueId));
mkdir(folder);
writetable(rows,fullfile(folder,'逐帧跟踪与BER.csv'),'Encoding','UTF-8');
writetable(seq,fullfile(folder,'各序列指标.csv'),'Encoding','UTF-8');
protocol = struct('status','rendering','matlab_version',version,'archive',string(source), ...
    'runs',{configuration},'source_versions',{sourceVersions},'camera_dose',dose, ...
    'camera_guide_noise_seed',650671,'wave_seeds',expectedSeeds,'num_archived_frames_per_seed',100, ...
    'time_sample_s',0.04,'paired_methods',["fixed","ideal","delayed"], ...
    'power_integration','native aligned map, exact disk-pixel overlap of piecewise-constant pixels', ...
    'assumptions','independent wave seeds, 6C static shared average scattering halo, idealized OOK thresholds', ...
    'detector',detector,'tx_on_w',0.001,'tx_off_w',0,'tx_avg_w',0.0005,'ook_sanity_check',baseline);
protocolFile = fullfile(folder,'运行协议.json');
write_json(protocolFile,protocol);
uwld_study_report(folder,rows,seq,baseline);
reportFiles = dir(folder);
reportFiles = {reportFiles(~[reportFiles.isdir]).name};
reportFiles(strcmp(reportFiles,'运行协议.json')) = [];
protocol.output_versions = cellfun(@(name) struct('file',name,'sha256',file_sha256(fullfile(folder,name))), ...
    reportFiles,'UniformOutput',false);
protocol.status = 'complete';
write_json(protocolFile,protocol);
fprintf('STUDY_OUTPUT=%s\n',folder);
end

function write_json(file,data)
stream = fopen(file,'w','n','UTF-8');
assert(stream>=0,'无法写入运行协议。');
cleanup = onCleanup(@() fclose(stream)); %#ok<NASGU>
fprintf(stream,'%s\n',jsonencode(data,'PrettyPrint',true));
end

function hex = file_sha256(file)
stream = fopen(file,'rb');
assert(stream>=0,'无法读取待校验文件 %s。',file);
cleanup = onCleanup(@() fclose(stream)); %#ok<NASGU>
digest = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(stream)
    bytes = fread(stream,2^20,'*int8');
    if ~isempty(bytes)
        digest.update(bytes);
    end
end
hex = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

