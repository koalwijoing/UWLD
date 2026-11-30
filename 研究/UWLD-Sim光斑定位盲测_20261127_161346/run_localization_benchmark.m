function run_localization_benchmark(mode)
%RUN_LOCALIZATION_BENCHMARK UWLD-Sim v0.1 单帧光斑定位盲测驱动。
% 阶段：precheck / develop / select / freeze / test / score / summary / figures / all
% 盲测流程：select 只用 validation；freeze 写 frozen_protocol.json 并记录指纹；
% test 只读 结果/input_index.csv 与 test 划分的 camera_e，写出 test_predictions.csv
% 及指纹（不读真值）；score 才读取 labels.csv 真值并生成 test_scores.csv。
% 坐标约定：预测为零基连续像素坐标 [col0,row0]，左上角 [0,0]，列向右、行向下，
% 即“1 基像素中心索引 - 1”，值域 [0,143]。图中叠加时列、行各 +1。
arguments
    mode (1,1) string {mustBeMember(mode,["precheck","develop","select","freeze","test","score","summary","figures","all"])} = "all"
end
root = fileparts(mfilename('fullpath'));
prodRoot = 'E:\UWLD';
dsRoot = fullfile(prodRoot,'数据集','UWLD-Sim-v0.1');
addpath(root,'-begin');
addpath(prodRoot,'-begin');
for d = ["结果","日志","图","work"]
    if ~isfolder(fullfile(root,d)), mkdir(fullfile(root,d)); end
end
ctx = struct('root',root,'prodRoot',prodRoot,'dsRoot',dsRoot);
stamp = datestr(now,'yyyymmdd_HHMMSS');
diary(char(fullfile(root,'日志',sprintf('run_%s_%s.log',mode,stamp))));
diaryKeep = onCleanup(@() diary('off')); %#ok<NASGU>
fprintf('==== run_localization_benchmark mode=%s ====\n',mode);
fprintf('MATLAB %s | 开始 %s\n', version, datestr(now,'yyyy-mm-dd HH:MM:SS'));
fprintf('本轮目录：%s\n', root);
switch mode
    case "precheck", phase_precheck(ctx);
    case "develop", phase_develop(ctx);
    case "select", phase_select(ctx);
    case "freeze", phase_freeze(ctx);
    case "test", phase_test(ctx);
    case "score", phase_score(ctx);
    case "summary", phase_summary(ctx);
    case "figures", phase_figures(ctx);
    case "all"
        phase_precheck(ctx);
        phase_develop(ctx);
        phase_select(ctx);
        phase_freeze(ctx);
        phase_test(ctx);
        phase_score(ctx);
        phase_summary(ctx);
        phase_figures(ctx);
end
fid = fopen(fullfile(root,'work',sprintf('DONE_%s.txt',mode)),'w');
fprintf(fid,'%s\n',datestr(now,'yyyy-mm-dd HH:MM:SS'));
fclose(fid);
fprintf('ALL_DONE %s\n', datestr(now,'yyyy-mm-dd HH:MM:SS'));
end

% =====================================================================
function P = paths(ctx)
P = struct();
P.root = ctx.root;
P.dsRoot = ctx.dsRoot;
P.labels = fullfile(ctx.dsRoot,'labels.csv');
P.manifest = fullfile(ctx.dsRoot,'manifest.csv');
P.splits = fullfile(ctx.dsRoot,'splits.csv');
P.sha = fullfile(ctx.dsRoot,'SHA256.csv');
P.metadata = fullfile(ctx.dsRoot,'metadata.json');
P.validation = fullfile(ctx.dsRoot,'validation.json');
P.inputIndex = fullfile(ctx.root,'结果','input_index.csv');
P.freeze = fullfile(ctx.root,'frozen_protocol.json');
P.freezeFp = fullfile(ctx.root,'结果','freeze_fingerprint.json');
P.coord = fullfile(ctx.root,'结果','coordinate_mapping.json');
P.predFp = fullfile(ctx.root,'结果','test_predictions_fingerprint.json');
P.scoreFp = fullfile(ctx.root,'结果','score_fingerprint.json');
P.testPred = fullfile(ctx.root,'test_predictions.csv');
P.testScores = fullfile(ctx.root,'test_scores.csv');
end

function c = local_sha256(path)
% Windows certutil 计算 SHA256（大写；失败返回 ""）。
c = "";
[status,out] = system(sprintf('certutil -hashfile "%s" SHA256', char(path)));
if status~=0, return; end
tok = regexp(out,'[0-9A-Fa-f]{64}','match','once');
if ~isempty(tok), c = upper(string(tok)); end
end

function write_json(path,obj)
fid = fopen(path,'w','n','UTF-8');
assert(fid>0,'无法写入 %s',path);
fwrite(fid,jsonencode(obj,'PrettyPrint',true));
fclose(fid);
end

function obj = read_json(path)
fid = fopen(path,'r','n','UTF-8');
assert(fid>0,'无法读取 %s',path);
txt = fread(fid,[1 inf],'*char');
fclose(fid);
obj = jsondecode(txt);
end

function T = read_csv(path)
assert(isfile(path),'缺少文件：%s',path);
T = readtable(path,'TextType','string','Encoding','UTF-8','Delimiter',',');
end

function D = load_dataset(ctx)
P = paths(ctx);
D = struct();
D.labels = read_csv(P.labels);
D.manifest = read_csv(P.manifest);
D.splits = read_csv(P.splits);
D.metadata = read_json(P.metadata);
D.validation = read_json(P.validation);
D.sha = read_csv(P.sha);
end

function idx = load_input_index(ctx)
T = read_csv(paths(ctx).inputIndex);
idx = T;
end

function env = record_environment(ctx)
fprintf('\n---- 环境与输入 ----\n');
env = struct();
env.matlab_version = version;
env.matlab_release = version('-release');
v = ver('comm');
if isempty(v), env.comm_toolbox = ""; else, env.comm_toolbox = string(v.Version); end
fprintf('MATLAB %s (%s)；Communications Toolbox %s\n',env.matlab_version,env.matlab_release,env.comm_toolbox);
[~,gh] = system('git -C "E:/UWLD" rev-parse HEAD');
env.git_head = strtrim(string(gh));
[~,gs] = system('git -C "E:/UWLD" status --short');
env.git_status = splitlines(strtrim(string(gs)));
fprintf('git HEAD %s\n',env.git_head);
w = which('uwld_localize','-all');
env.which_uwld_localize = string(w);
fprintf('which uwld_localize: %s\n',strjoin(string(w),' | '));
fid = fopen(fullfile(ctx.root,'日志','environment.txt'),'w','n','UTF-8');
fprintf(fid,'MATLAB: %s (%s)\n',env.matlab_version,env.matlab_release);
fprintf(fid,'Communications Toolbox: %s\n',env.comm_toolbox);
fprintf(fid,'git HEAD: %s\n',env.git_head);
fprintf(fid,'git status --short:\n%s\n',strjoin(env.git_status,newline));
fprintf(fid,'which uwld_localize -all:\n%s\n',strjoin(env.which_uwld_localize,newline));
fprintf(fid,'记录时间: %s\n',datestr(now,'yyyy-mm-dd HH:MM:SS'));
fclose(fid);
end

function rows = empty_checks()
rows = struct('check',{},'item',{},'expected',{},'actual',{},'unit',{},'pass',{},'source',{});
end

function rows = add_row(rows,check,item,expected,actual,unit,pass,source)
r = struct('check',string(check),'item',string(item),'expected',string(expected), ...
    'actual',string(actual),'unit',string(unit),'pass',logical(pass),'source',string(source));
rows(end+1) = r;
end

function save_checks(rows,path)
T = struct2table(rows);
writetable(T,path,'Encoding','UTF-8');
fprintf('检查项：%d 行，%d 不通过\n',height(T),nnz(~T.pass));
if any(~T.pass)
    bad = T(~T.pass,:);
    for k = 1:min(height(bad),20)
        fprintf('  [不通过] %s | %s | 期望=%s 实际=%s\n',bad.check(k),bad.item(k),bad.expected(k),bad.actual(k));
    end
end
end

function s = fmtnum(x)
if isnumeric(x) && isscalar(x) && isfinite(x)
    s = string(sprintf('%.12g',double(x)));
else
    s = string(x);
end
end
% =====================================================================
function out = ternary(cond,a,b)
if cond, out = a; else, out = b; end
end

function write_text(path,txt)
fid = fopen(path,'w','n','UTF-8');
assert(fid>0,'无法写入 %s',path);
fwrite(fid,txt);
fclose(fid);
end

% =====================================================================
function phase_precheck(ctx)
fprintf('\n---- 阶段 precheck：环境、指纹、划分、索引、坐标 ----\n');
P = paths(ctx);
env = record_environment(ctx);
D = load_dataset(ctx);
chk = empty_checks();
chk = add_row(chk,'ENV','MATLAB 版本',"R2025a",env.matlab_release,"release",env.matlab_release=="2025a","version");
chk = add_row(chk,'ENV','which uwld_localize 指向主工程',1,numel(env.which_uwld_localize),"count", ...
    numel(env.which_uwld_localize)==1 && strcmpi(char(env.which_uwld_localize(1)),'E:\UWLD\uwld_localize.m'),"which('uwld_localize','-all')");

% ---- 数据集 SHA256 与字节 ----
fprintf('核对数据集 SHA256：%d 项（含 15 个约 41.5 MB 的 sequences MAT）\n',height(D.sha));
shaRows = struct('file',{},'path',{},'bytes',{},'sha256',{},'expected_sha256',{},'pass',{});
for k = 1:height(D.sha)
    rel = char(D.sha.file(k));
    p = fullfile(ctx.dsRoot,rel);
    actualBytes = NaN; actualSha = "";
    if isfile(p)
        st = dir(p); actualBytes = st.bytes;
        actualSha = local_sha256(p);
    end
    pass = isfile(p) && actualBytes==double(D.sha.bytes(k)) && strcmpi(actualSha,upper(string(D.sha.sha256(k))));
    shaRows(end+1) = struct('file',string(rel),'path',string(p),'bytes',actualBytes, ...
        'sha256',actualSha,'expected_sha256',upper(string(D.sha.sha256(k))),'pass',pass); %#ok<AGROW>
    fprintf('  %-42s %s\n',rel,char(ternary(pass,'OK','不通过')));
end
ShaT = struct2table(shaRows);
writetable(ShaT,fullfile(ctx.root,'结果','dataset_sha_check.csv'),'Encoding','UTF-8');
copyfile(P.sha,fullfile(ctx.root,'结果','dataset_sha256_reference.csv'));
chk = add_row(chk,'SHA','数据集 SHA256/bytes 全量核对',height(D.sha),nnz(ShaT.pass),"files",all(ShaT.pass),"数据集 SHA256.csv");

% ---- 规模 ----
splitNames = ["train","validation","test"];
expFrames = [900 300 300];
expObs = [2700 900 900];
expSeqs = [9 3 3];
expSeeds = [3 1 1];
counters = struct();
for i = 1:3
    sn = splitNames(i);
    lab = D.labels(D.labels.split==sn,:);
    man = D.manifest(D.manifest.split==sn,:);
    nLab = height(lab); nObs = height(man);
    nSeq = numel(unique(double(man.wave_seed)*100 + double(man.level)));
    nSeed = numel(unique(man.wave_seed));
    counters.(char(sn)) = struct('n_frames',nLab,'n_observations',nObs,'n_sequences',nSeq,'n_wave_seeds',nSeed);
    chk = add_row(chk,'SCALE',sn+" 干净帧数",expFrames(i),nLab,"frames",nLab==expFrames(i),"labels.csv");
    chk = add_row(chk,'SCALE',sn+" 带噪观测数",expObs(i),nObs,"observations",nObs==expObs(i),"manifest.csv");
    chk = add_row(chk,'SCALE',sn+" 序列数",expSeqs(i),nSeq,"sequences",nSeq==expSeqs(i),"manifest.csv");
    chk = add_row(chk,'SCALE',sn+" 波动种子数",expSeeds(i),nSeed,"seeds",nSeed==expSeeds(i),"manifest.csv");
end
write_json(fullfile(ctx.root,'结果','precheck_counters.json'),counters);

% ---- 唯一性与三对一 ----
chk = add_row(chk,'IDX','frame_id 唯一',height(D.labels),numel(unique(D.labels.frame_id)),"ids", ...
    height(D.labels)==numel(unique(D.labels.frame_id)),"labels.csv");
chk = add_row(chk,'IDX','observation_id 唯一',height(D.manifest),numel(unique(D.manifest.observation_id)),"ids", ...
    height(D.manifest)==numel(unique(D.manifest.observation_id)),"manifest.csv");
[gMan,~] = findgroups(D.manifest.frame_id);
cntPerFrame = accumarray(gMan,1);
chk = add_row(chk,'IDX','manifest 每帧观测数恒为 3',3,[min(cntPerFrame) max(cntPerFrame)],"rows/frame",all(cntPerFrame==3),"manifest.csv");
sortedMan = sortrows(D.manifest,{'frame_id','mat_dose1'});
d1 = double(sortedMan.mat_dose1);
doseMat = reshape(sortedMan.dose, 3, []);
doseMat1 = reshape(reshape(d1,3,[]),3,[]);
doseMap = ["high","medium","low"];
okDoseOrder = all(doseMat1 == repmat([1;2;3],1,size(doseMat1,2)),'all') && ...
    all(doseMat == repmat(doseMap(:),1,size(doseMat,2)),'all');
chk = add_row(chk,'IDX','每帧 high/medium/low 与 mat_dose1=1/2/3 对应',"3 行按 1/2/3", ...
    "行数="+string(size(doseMat,2)),"rows",okDoseOrder,"manifest.csv 排序后");

% ---- 种子划分互斥与 splits.csv ----
[gSeed,seedIds] = findgroups(D.labels.wave_seed);
nSplitPerSeed = splitapply(@(x) numel(unique(x)), D.labels.split, gSeed);
chk = add_row(chk,'SPLIT','每个波动种子只属于一个集合',1,max(nSplitPerSeed),"splits/seed",all(nSplitPerSeed==1),"labels.csv");
seedSplitFromLabels = strings(numel(seedIds),1);
for k = 1:numel(seedIds)
    sub = D.labels(D.labels.wave_seed==seedIds(k),:);
    seedSplitFromLabels(k) = sub.split(1);
end
okSplitsCsv = all(string(D.splits.split) == seedSplitFromLabels(ismember(double(D.splits.wave_seed),double(seedIds))));
chk = add_row(chk,'SPLIT','splits.csv 与 labels.csv 划分一致',"一致","一致","-",okSplitsCsv,"splits.csv");
okSeedSets = true;
seedSets = struct('train',[638000 638001 638002],'validation',638003,'test',638004);
for i = 1:3
    sn = splitNames(i);
    got = sort(unique(D.labels.wave_seed(D.labels.split==sn))).';
    okSeedSets = okSeedSets && isequal(double(got), double(seedSets.(char(sn))));
    chk = add_row(chk,'SPLIT',sn+" 波动种子集合",mat2str(double(seedSets.(char(sn)))),mat2str(double(got)),"seeds", ...
        isequal(double(got),double(seedSets.(char(sn)))),"labels.csv");
end

% ---- 索引合法性 ----
chk = add_row(chk,'INDEX','frame0 范围 0..99',"[0 99]",mat2str([min(D.labels.frame0) max(D.labels.frame0)]),"index", ...
    all(D.labels.frame0>=0 & D.labels.frame0<=99),"labels.csv");
chk = add_row(chk,'INDEX','mat_frame1 == frame0 + 1',"equality",mat2str([min(D.labels.mat_frame1-D.labels.frame0) max(D.labels.mat_frame1-D.labels.frame0)]),"index", ...
    all(double(D.labels.mat_frame1)==double(D.labels.frame0)+1),"labels.csv");
chk = add_row(chk,'INDEX','mat_dose1 ∈ {1,2,3}',"[1 3]",mat2str([min(D.manifest.mat_dose1) max(D.manifest.mat_dose1)]),"index", ...
    all(ismember(double(D.manifest.mat_dose1),[1 2 3])),"manifest.csv");
chk = add_row(chk,'INDEX','level ∈ {0,3,6}',"[0 3 6]",mat2str(unique(D.labels.level).'),"level", ...
    all(ismember(double(D.labels.level),[0 3 6])),"labels.csv");
maxTimeErr = max(abs(double(D.labels.time_s) - 0.04*double(D.labels.frame0)));
chk = add_row(chk,'INDEX','time_s == 0.04*frame0（最大绝对误差）',0,maxTimeErr,"s",maxTimeErr<1e-12,"labels.csv");
missingMat = 0;
for k = 1:height(D.labels)
    if ~isfile(fullfile(ctx.dsRoot,char(D.labels.mat_file(k)))), missingMat = missingMat+1; end
end
chk = add_row(chk,'INDEX','mat_file 全部存在',0,missingMat,"missing",missingMat==0,"labels.csv");
[gSeq,~] = findgroups(double(D.labels.wave_seed), double(D.labels.level));
nPerSeq = splitapply(@numel, D.labels.frame_id, gSeq);
chk = add_row(chk,'INDEX','每（种子,级数）序列 100 帧',100,mat2str(unique(nPerSeq).'),"frames",all(nPerSeq==100),"labels.csv");
frameSpan = splitapply(@(x) numel(unique(x)), D.labels.frame0, gSeq);
chk = add_row(chk,'INDEX','每序列 frame0 无重复且覆盖 0..99',100,mat2str(unique(frameSpan).'),"frames",all(frameSpan==100),"labels.csv");

% ---- 真值与功率口径 ----
chk = add_row(chk,'VAL','truth_col0 ∈ [0,143]',"[0 143]",mat2str([min(D.labels.truth_col0) max(D.labels.truth_col0)],5),"px", ...
    all(D.labels.truth_col0>=0 & D.labels.truth_col0<=143),"labels.csv");
chk = add_row(chk,'VAL','truth_row0 ∈ [0,143]',"[0 143]",mat2str([min(D.labels.truth_row0) max(D.labels.truth_row0)],5),"px", ...
    all(D.labels.truth_row0>=0 & D.labels.truth_row0<=143),"labels.csv");
wp = double(D.labels.window_power_w);
relRange = (max(wp)-min(wp))/mean(wp);
chk = add_row(chk,'VAL','window_power_w 恒定（相对极差）',"<=1e-12",relRange,"-",relRange<=1e-12,"labels.csv");

% ---- MAT 结构与真值交叉核对 ----
fprintf('核对 MAT 结构（15 个序列）...\n');
seeds = unique(double(D.labels.wave_seed)).';
levels = [0 3 6];
xRef = []; yRef = [];
maxTruthColDiff = 0; maxTruthRowDiff = 0; maxXYDiff = 0;
matOkCount = 0; matTotal = 0;
for s = seeds
    for lv = levels
        matTotal = matTotal + 1;
        matPath = fullfile(ctx.dsRoot,sprintf('sequences/L%d_seed%d.mat',lv,s));
        if ~isfile(matPath)
            chk = add_row(chk,'MAT',sprintf('L%d_seed%d 存在',lv,s),"存在","缺失","-",false,"sequences/");
            continue
        end
        mf = matfile(matPath);
        w = whos(mf); nm = string({w.name});
        hasFields = all(ismember(["camera_e","clean_w","x_m","y_m","truth_col_row0","truth_xy_m"],nm));
        sz = struct();
        for k = 1:numel(w)
            if w(k).name=="camera_e", sz.camera_e = w(k).size; end
            if w(k).name=="clean_w", sz.clean_w = w(k).size; end
            if w(k).name=="x_m", sz.x_m = w(k).size; end
            if w(k).name=="y_m", sz.y_m = w(k).size; end
            if w(k).name=="truth_col_row0", sz.truth = w(k).size; end
        end
        x = mf.x_m; y = mf.y_m; tcr = mf.truth_col_row0; txy = mf.truth_xy_m;
        if isempty(xRef), xRef = x; yRef = y; end
        sameGrid = isequal(size(x),[1 144]) && isequal(size(y),[1 144]) && ...
            max(abs(x-xRef))<1e-15 && max(abs(y-yRef))<1e-15;
        ok = hasFields && sameGrid && isequal(sz.camera_e,[144 144 100 3]) && ...
            isequal(sz.clean_w,[144 144 100]) && isequal(sz.truth,[100 2]) && ...
            all(diff(x)>0) && all(diff(y)<0) && ...
            abs(mean(diff(x))-24e-3/144)<1e-15 && abs(mean(-diff(y))-24e-3/144)<1e-15;
        subL = D.labels(D.labels.wave_seed==s & D.labels.level==lv,:);
        subL = sortrows(subL,'frame0');
        okFrame = height(subL)==100 && isequal(double(subL.frame0).',0:99);
        if okFrame
            maxTruthColDiff = max(maxTruthColDiff,max(abs(double(subL.truth_col0)-tcr(:,1))));
            maxTruthRowDiff = max(maxTruthRowDiff,max(abs(double(subL.truth_row0)-tcr(:,2))));
            maxXYDiff = max(maxXYDiff,max(abs(double(subL.truth_x_m)-txy(:,1))));
            maxXYDiff = max(maxXYDiff,max(abs(double(subL.truth_y_m)-txy(:,2))));
        end
        matOkCount = matOkCount + double(ok && okFrame);
        if ~ok || ~okFrame
            chk = add_row(chk,'MAT',sprintf('L%d_seed%d 结构/尺寸',lv,s),"合法","非法","-",false,"sequences/");
        end
    end
end
chk = add_row(chk,'MAT','15 个序列 MAT 结构、尺寸与网格一致',matTotal,matOkCount,"sequences",matOkCount==matTotal,"sequences/");
chk = add_row(chk,'MAT','labels 与 MAT truth_col0 最大绝对差',"<=1e-9",maxTruthColDiff,"px",maxTruthColDiff<=1e-9,"labels vs truth_col_row0");
chk = add_row(chk,'MAT','labels 与 MAT truth_row0 最大绝对差',"<=1e-9",maxTruthRowDiff,"px",maxTruthRowDiff<=1e-9,"labels vs truth_col_row0");
chk = add_row(chk,'MAT','labels 与 MAT truth_xy_m 最大绝对差',"<=1e-15",maxXYDiff,"m",maxXYDiff<=1e-15,"labels vs truth_xy_m");

% ---- 坐标映射 ----
pitch = mean(diff(xRef));
yPitch = mean(-diff(yRef));
fixedCol = (0-xRef(1))/pitch;
fixedRow = (yRef(1)-0)/yPitch;
colPred = (double(D.labels.truth_x_m)-xRef(1))/pitch;
rowPred = (yRef(1)-double(D.labels.truth_y_m))/yPitch;
maxColRes = max(abs(colPred-double(D.labels.truth_col0)));
maxRowRes = max(abs(rowPred-double(D.labels.truth_row0)));
chk = add_row(chk,'COORD','像素间距 == 24 mm / 144',24/144,pitch*1e3,"mm",abs(pitch-24e-3/144)<1e-15,"MAT x_m");
chk = add_row(chk,'COORD','物理 (0,0) 映射 col0（图心）',71.5,fixedCol,"px",abs(fixedCol-71.5)<1e-9,"MAT x_m");
chk = add_row(chk,'COORD','物理 (0,0) 映射 row0（图心）',71.5,fixedRow,"px",abs(fixedRow-71.5)<1e-9,"MAT y_m");
chk = add_row(chk,'COORD','x_m→col0 线性映射最大残差',"<=1e-9",maxColRes,"px",maxColRes<=1e-9,"labels.csv + MAT x_m");
chk = add_row(chk,'COORD','y_m→row0 线性映射最大残差',"<=1e-9",maxRowRes,"px",maxRowRes<=1e-9,"labels.csv + MAT y_m");
coord = struct();
coord.dataset = "UWLD-Sim v0.1";
coord.pixel_pitch_m = pitch;
coord.pixel_pitch_mm = pitch*1e3;
coord.x_m_first = xRef(1); coord.x_m_last = xRef(end);
coord.y_m_first = yRef(1); coord.y_m_last = yRef(end);
coord.col0_formula = "col0 = (x_m - x_m_first)/pixel_pitch_m";
coord.row0_formula = "row0 = (y_m_first - y_m)/pixel_pitch_m";
coord.physical_origin_col0 = fixedCol;
coord.physical_origin_row0 = fixedRow;
coord.truth_mapping_max_abs_residual_col_px = maxColRes;
coord.truth_mapping_max_abs_residual_row_px = maxRowRes;
coord.camera_e_layout = "camera_e(行,列,帧1基,信号档1基)：行沿物理 −y，列沿物理 +x";
coord.image_coordinate = "零基连续像素坐标 [col0,row0]，左上 [0,0]，列向右、行向下，值域 [0,143]；1 基索引 = 零基 + 1";
coord.plot_note = "imagesc 叠加时列、行各 +1";
coord.grid_pixels = 144;
coord.window_m = 24e-3;
coord.truth_definition = "无噪联合场整窗能量质心（labels.csv truth_col0/truth_row0）";
write_json(P.coord,coord);

% ---- 输入索引表（不含真值） ----
doseMap = ["high","medium","low"];
doseIndex = zeros(height(D.manifest),1);
for k = 1:height(D.manifest)
    doseIndex(k) = find(doseMap==D.manifest.dose(k),1);
end
splitOrder = zeros(height(D.manifest),1);
splitOrder(D.manifest.split=="train") = 1;
splitOrder(D.manifest.split=="validation") = 2;
splitOrder(D.manifest.split=="test") = 3;
idxT = table(D.manifest.observation_id, D.manifest.frame_id, D.manifest.split, ...
    D.manifest.wave_seed, D.manifest.level, D.manifest.dose, doseIndex, ...
    D.manifest.frame0, D.manifest.mat_file, D.manifest.mat_frame1, D.manifest.mat_dose1, splitOrder, ...
    'VariableNames',{'observation_id','frame_id','split','wave_seed','level','dose','dose_index', ...
    'frame0','mat_file','mat_frame1','mat_dose1','split_order'});
idxT = sortrows(idxT,{'split_order','wave_seed','level','frame0','dose_index'});
assert(~any(ismember(idxT.Properties.VariableNames,["truth_col0","truth_row0","truth_x_m","truth_y_m"])), ...
    '输入索引表不得含真值列。');
writetable(idxT,P.inputIndex,'Encoding','UTF-8');
chk = add_row(chk,'INDEX','输入索引表行数（无真值列）',height(D.manifest),height(idxT),"rows",height(idxT)==height(D.manifest),"结果/input_index.csv");

% ---- 保存与汇总 ----
save_checks(chk,fullfile(ctx.root,'结果','precheck_summary.csv'));
chkT = struct2table(chk);
nPass = nnz(chkT.pass);
fprintf('precheck：%d/%d 项通过\n',nPass,height(chkT));
lines = strings(0,1);
lines(end+1) = "# UWLD-Sim 光斑定位盲测 · 预检记录（precheck）";
lines(end+1) = "";
lines(end+1) = "- 生成时间：" + string(datestr(now,'yyyy-mm-dd HH:MM:SS'));
lines(end+1) = "- 数据集：" + string(ctx.dsRoot);
lines(end+1) = "- MATLAB：" + string(version) + "（" + string(version('-release')) + "）";
lines(end+1) = "- git HEAD：" + env.git_head;
lines(end+1) = "";
lines(end+1) = "## 规模（labels / manifest）";
lines(end+1) = "";
lines(end+1) = "| 划分 | 干净帧数 | 带噪观测数 | 序列数 | 波动种子数 |";
lines(end+1) = "| --- | ---: | ---: | ---: | ---: |";
for i = 1:3
    c = counters.(char(splitNames(i)));
    lines(end+1) = sprintf("| %s | %d | %d | %d | %d |",splitNames(i),c.n_frames,c.n_observations,c.n_sequences,c.n_wave_seeds);
end
lines(end+1) = "";
lines(end+1) = "## 坐标映射";
lines(end+1) = "";
lines(end+1) = sprintf("- 像素间距 %.12g mm（24 mm / 144），x_m 由 %.12g m 到 %.12g m，y_m 递减。",pitch*1e3,xRef(1),xRef(end));
lines(end+1) = sprintf("- 物理 (0,0) → col0=%.12f、row0=%.12f（居中 144 网格为 [71.5,71.5]）。",fixedCol,fixedRow);
lines(end+1) = sprintf("- labels 真值坐标线性映射最大残差：col %.3g px，row %.3g px。",maxColRes,maxRowRes);
lines(end+1) = "";
lines(end+1) = "## 检查结果";
lines(end+1) = "";
lines(end+1) = sprintf("- 检查项总数 **%d**，通过 **%d**，不通过 **%d**。",height(chkT),nPass,height(chkT)-nPass);
lines(end+1) = "- 逐项明细：[precheck_summary.csv](结果/precheck_summary.csv)；SHA256 逐文件：[dataset_sha_check.csv](结果/dataset_sha_check.csv)。";
write_text(fullfile(ctx.root,'结果','precheck_notes.md'),strjoin(lines,newline));
if any(~chkT.pass)
    error('LSB:PrecheckFailed','预检有 %d 项不通过，详见 结果/precheck_summary.csv',height(chkT)-nPass);
end
fprintf('precheck 完成。\n');
end
% =====================================================================
function base = base_config()
base = struct('method_id',"",'method',"",'config_id',"",'is_fixed',false, ...
    'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06,'roi_radius',6, ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',8, ...
    'fixed_col0',NaN,'fixed_row0',NaN);
end

function cfgs = candidate_configs(coord) %#ok<INUSD>
cfgs = struct([]);
c = base_config();
c.method_id = "M1"; c.method = "M1"; c.config_id = "M1_default"; c.peak_fraction = 0.06;
cfgs = [cfgs, c];
for frac = [0.06 0.10 0.20]
    c = base_config();
    c.method_id = "M2"; c.method = "M2"; c.peak_fraction = frac;
    c.config_id = "M2_f" + string(sprintf('%02d',round(frac*100)));
    cfgs = [cfgs, c];
end
for roi = [6 9]
    c = base_config();
    c.method_id = "M3"; c.method = "M3"; c.peak_fraction = 0.06; c.roi_radius = roi;
    c.config_id = "M3_r" + string(roi);
    cfgs = [cfgs, c];
end
end

function cfgs = final_configs(frozen)
% 从 frozen_protocol.json 还原四个正式方法配置（M0 固定坐标）。
coord = frozen.coordinates;
cfgs = struct([]);
c = base_config(); c.method_id = "M0"; c.method = "M0"; c.config_id = "M0_fixed_axis";
c.is_fixed = true; c.fixed_col0 = coord.physical_origin_col0; c.fixed_row0 = coord.physical_origin_row0;
cfgs = [cfgs, c];
c = base_config(); c.method_id = "M1"; c.method = "M1"; c.config_id = "M1_default";
c.border_pixels = frozen.methods.M1.border_pixels; c.noise_sd_factor = frozen.methods.M1.noise_sd_factor;
c.peak_fraction = frozen.methods.M1.peak_fraction;
cfgs = [cfgs, c];
c = base_config(); c.method_id = "M2"; c.method = "M2";
c.config_id = frozen.methods.M2.winner_config_id;
c.peak_fraction = frozen.methods.M2.winner_peak_fraction;
c.border_pixels = frozen.methods.M2.border_pixels; c.noise_sd_factor = frozen.methods.M2.noise_sd_factor;
cfgs = [cfgs, c];
c = base_config(); c.method_id = "M3"; c.method = "M3";
c.config_id = frozen.methods.M3.winner_config_id;
c.roi_radius = frozen.methods.M3.winner_roi_radius;
c.peak_fraction = frozen.methods.M3.peak_fraction;
c.border_pixels = frozen.methods.M3.border_pixels; c.noise_sd_factor = frozen.methods.M3.noise_sd_factor;
c.fit_max_iter = frozen.methods.M3.fit_max_iter;
c.fit_max_fun_evals = frozen.methods.M3.fit_max_fun_evals;
c.fit_width_init_px = frozen.methods.M3.fit_width_init_px;
c.fit_abs_param_limit = frozen.methods.M3.fit_abs_param_limit;
cfgs = [cfgs, c];
end

function R = predict_rows(ctx, idxSub, cfgs, coord, doTiming)
% 按 mat_file 分组读取 camera_e 并逐（观测 × 配置）预测；只读输入索引与相机帧，
% 不读取 labels.csv / clean_w / truth 字段。计时仅包含定位函数调用（不含读盘）。
nObs = height(idxSub);
nCfg = numel(cfgs);
n = nObs * nCfg;
observation_id = strings(n,1); frame_id = strings(n,1); split = strings(n,1);
wave_seed = NaN(n,1); level = NaN(n,1); dose = strings(n,1); dose_index = NaN(n,1);
frame0 = NaN(n,1); method_id = strings(n,1); config_id = strings(n,1);
pred_col0 = NaN(n,1); pred_row0 = NaN(n,1); valid = false(n,1);
failure_reason = strings(n,1); runtime_ms = NaN(n,1);
toLocalCfg = @(c) struct('method',c.method,'config_id',c.config_id,'border_pixels',c.border_pixels, ...
    'noise_sd_factor',c.noise_sd_factor,'peak_fraction',c.peak_fraction,'roi_radius',c.roi_radius, ...
    'fit_max_iter',c.fit_max_iter,'fit_max_fun_evals',c.fit_max_fun_evals, ...
    'fit_width_init_px',c.fit_width_init_px,'fit_abs_param_limit',c.fit_abs_param_limit);
files = unique(idxSub.mat_file,'stable');
% 预热（不计时）
firstRow = find(idxSub.mat_file==files(1),1);
mfW = matfile(fullfile(ctx.dsRoot,char(files(1))));
imgW = double(mfW.camera_e(:,:,double(idxSub.mat_frame1(firstRow)),double(idxSub.mat_dose1(firstRow))));
for c = 1:nCfg
    if ~cfgs(c).is_fixed
        lsb_localize(imgW,toLocalCfg(cfgs(c)));
    end
end
fprintf('预测 %d 个观测 × %d 个配置 = %d 条\n',nObs,nCfg,n);
k = 0;
tPhase = tic;
for iFile = 1:numel(files)
    mf = matfile(fullfile(ctx.dsRoot,char(files(iFile))));
    rowsFile = idxSub(idxSub.mat_file==files(iFile),:);
    for j = 1:height(rowsFile)
        img = double(mf.camera_e(:,:,double(rowsFile.mat_frame1(j)),double(rowsFile.mat_dose1(j))));
        for c = 1:nCfg
            k = k + 1;
            if cfgs(c).is_fixed
                t0 = tic;
                pred = struct('valid',true,'col0',coord.physical_origin_col0, ...
                    'row0',coord.physical_origin_row0,'failure_reason',"");
                rt = toc(t0) * 1000;
            else
                t0 = tic;
                [pred,~] = lsb_localize(img,toLocalCfg(cfgs(c)));
                rt = toc(t0) * 1000;
            end
            observation_id(k) = rowsFile.observation_id(j);
            frame_id(k) = rowsFile.frame_id(j);
            split(k) = rowsFile.split(j);
            wave_seed(k) = double(rowsFile.wave_seed(j));
            level(k) = double(rowsFile.level(j));
            dose(k) = rowsFile.dose(j);
            dose_index(k) = double(rowsFile.dose_index(j));
            frame0(k) = double(rowsFile.frame0(j));
            method_id(k) = cfgs(c).method_id;
            config_id(k) = cfgs(c).config_id;
            pred_col0(k) = pred.col0;
            pred_row0(k) = pred.row0;
            valid(k) = pred.valid;
            failure_reason(k) = string(pred.failure_reason);
            runtime_ms(k) = rt;
        end
    end
    if ~doTiming
        runtime_ms(:) = NaN;
    end
end
fprintf('预测完成：%d 条，用时 %.1f s\n',k,toc(tPhase));
R = table(observation_id,frame_id,split,wave_seed,level,dose,dose_index,frame0, ...
    method_id,config_id,pred_col0,pred_row0,valid,failure_reason,runtime_ms);
end

function S = add_truth(ctx, R)
% 评分阶段才读取真值：按 frame_id 连接 labels.csv。
P = paths(ctx);
L = read_csv(P.labels);
L2 = L(:,{'frame_id','truth_col0','truth_row0','truth_x_m','truth_y_m'});
S = join(R,L2,'Keys','frame_id');
coord = read_json(P.coord);
S.dx_px = S.pred_col0 - S.truth_col0;
S.dy_px = S.pred_row0 - S.truth_row0;
S.error_px = hypot(S.dx_px,S.dy_px);
S.error_mm = S.error_px * coord.pixel_pitch_m * 1e3;
S.success_le_1px = S.valid & S.error_px <= 1;
S.success_le_2px = S.valid & S.error_px <= 2;
S.success_le_5px = S.valid & S.error_px <= 5;
end

% =====================================================================
function phase_develop(ctx)
fprintf('\n---- 阶段 develop：训练集小样本与流水线冒烟 ----\n');
P = paths(ctx);
assert(isfile(P.inputIndex),'缺少 结果/input_index.csv，请先运行 precheck。');
coord = read_json(P.coord);
idx = load_input_index(ctx);
tr = idx(idx.split=="train",:);
pick = tr(ismember(double(tr.wave_seed),638000) & double(tr.level)==6 & ...
    ismember(double(tr.frame0),[0 49 99]),:);
assert(height(pick)==9,'开发冒烟取样应为 9 个观测。');
cfgs = candidate_configs(coord);
R = predict_rows(ctx,pick,cfgs,coord,true);
writetable(R,fullfile(ctx.root,'结果','develop_smoke.csv'),'Encoding','UTF-8');
fprintf('开发冒烟：%d 条预测，有效 %d 条\n',height(R),nnz(R.valid));
% 失败原因分布
reasons = unique(R.failure_reason(R.valid==false));
for r = reasons.'
    fprintf('  失败原因 %s：%d\n',r,nnz(~R.valid & R.failure_reason==r));
end
fprintf('develop 完成。\n');
end

% =====================================================================
function phase_select(ctx)
fprintf('\n---- 阶段 select：validation 900 观测候选选型 ----\n');
P = paths(ctx);
coord = read_json(P.coord);
idx = load_input_index(ctx);
val = idx(idx.split=="validation",:);
assert(height(val)==900,'validation 观测数应为 900。');
cfgs = candidate_configs(coord);
R = predict_rows(ctx,val,cfgs,coord,true);
writetable(R,fullfile(ctx.root,'结果','validation_predictions.csv'),'Encoding','UTF-8');
S = add_truth(ctx,R);
writetable(S,fullfile(ctx.root,'结果','validation_scores.csv'),'Encoding','UTF-8');
cfgIds = strings(1,numel(cfgs));
for c = 1:numel(cfgs), cfgIds(c) = cfgs(c).config_id; end
nC = numel(cfgIds);
rows = struct('method_id',{},'config_id',{},'n_observations',{},'n_valid',{},'n_fail',{}, ...
    'success_le_1px_count',{},'success_le_1px_rate',{},'median_error_valid_px',{}, ...
    'mean_error_valid_px',{},'rmse_valid_px',{},'fail_peak_below_threshold',{}, ...
    'fail_empty_mask',{},'fail_fit_not_converged',{},'fail_invalid_center',{}, ...
    'fail_invalid_parameters',{},'fail_roi_too_small',{},'fail_other',{}, ...
    'rank',{},'selected',{},'simplicity',{},'rule_note',{});
for c = 1:nC
    sub = S(S.config_id==cfgIds(c),:);
    v = sub.valid; err = sub.error_px;
    nObs = height(sub); nValid = nnz(v);
    nLe1 = nnz(v & err<=1);
    medErr = median(err(v));
    meth = sub.method_id(1);
    r = struct();
    r.method_id = meth; r.config_id = cfgIds(c);
    r.n_observations = nObs; r.n_valid = nValid; r.n_fail = nObs-nValid;
    r.success_le_1px_count = nLe1; r.success_le_1px_rate = nLe1/nObs;
    r.median_error_valid_px = medErr;
    r.mean_error_valid_px = mean(err(v));
    r.rmse_valid_px = sqrt(mean(err(v).^2));
    reasons = sub.failure_reason(~v);
    r.fail_peak_below_threshold = nnz(reasons=="peak_below_threshold");
    r.fail_empty_mask = nnz(reasons=="empty_mask");
    r.fail_fit_not_converged = nnz(reasons=="fit_not_converged");
    r.fail_invalid_center = nnz(reasons=="invalid_center");
    r.fail_invalid_parameters = nnz(reasons=="invalid_parameters");
    r.fail_roi_too_small = nnz(reasons=="roi_too_small");
    r.fail_other = nnz(~ismember(reasons,["peak_below_threshold","empty_mask","fit_not_converged", ...
        "invalid_center","invalid_parameters","roi_too_small"]));
    r.rank = NaN; r.selected = false;
    if meth=="M2"
        r.simplicity = -cfgs(c).peak_fraction;  % 阈值越小越简单（接近 M1 口径）
    elseif meth=="M3"
        r.simplicity = -cfgs(c).roi_radius;    % ROI 越小越简单
    else
        r.simplicity = 0;
    end
    r.rule_note = "排序：有效且误差<=1px 的比例（分母 900）降序；再按有效预测误差中位数升序；同分取更简单配置";
    rows(end+1) = r; %#ok<AGROW>
end
Sel = struct2table(rows);
% 排名与胜出
methods = unique(Sel.method_id,'stable');
winner_M2 = ""; winner_M3 = "";
for mi = 1:numel(methods)
    meth = methods(mi);
    if meth=="M1"
        Sel.selected(Sel.method_id==meth) = true;
        Sel.rank(Sel.method_id==meth) = 1;
        continue
    end
    idxM = find(Sel.method_id==meth);
    [~,order] = sortrows([Sel.success_le_1px_rate(idxM), -Sel.median_error_valid_px(idxM), Sel.simplicity(idxM)], ...
        [1 2 3],{'descend','descend','descend'});
    rankM = zeros(numel(idxM),1);
    for k = 1:numel(order), rankM(order(k)) = k; end
    Sel.rank(idxM) = rankM;
    best = idxM(order(1));
    Sel.selected(best) = true;
    if meth=="M2", winner_M2 = Sel.config_id(best); end
    if meth=="M3", winner_M3 = Sel.config_id(best); end
end
writetable(Sel,fullfile(ctx.root,'validation_selection.csv'),'Encoding','UTF-8');
winners = struct('rule',"先按验证集 900 个观测中'返回有效中心且误差<=1px'的比例降序，再按有效预测误差中位数升序，同分取更简单配置", ...
    'selection_metric_note',"success_le_1px_rate 分母为全部 900 个应评观测；median_error_valid_px 只在有效预测上计算", ...
    'winner_M2',winner_M2,'winner_M3',winner_M3,'winner_M1',"M1_default", ...
    'validation_predictions_file',"结果/validation_predictions.csv", ...
    'validation_scores_file',"结果/validation_scores.csv", ...
    'selection_table_file',"validation_selection.csv", ...
    'selected_at',datestr(now,31));
write_json(fullfile(ctx.root,'结果','selection.json'),winners);
fprintf('M2 胜出：%s；M3 胜出：%s\n',winner_M2,winner_M3);
disp(Sel(:,["method_id","config_id","n_valid","success_le_1px_rate","median_error_valid_px","selected"]));
fprintf('select 完成。\n');
end

% =====================================================================
function phase_freeze(ctx)
fprintf('\n---- 阶段 freeze：写 frozen_protocol.json 并记录指纹 ----\n');
P = paths(ctx);
assert(isfile(P.coord),'缺少 结果/coordinate_mapping.json。');
coord = read_json(P.coord);
sel = read_json(fullfile(ctx.root,'结果','selection.json'));
selT = read_csv(fullfile(ctx.root,'validation_selection.csv'));
shaT = read_csv(fullfile(ctx.root,'结果','dataset_sha_check.csv'));
counters = read_json(fullfile(ctx.root,'结果','precheck_counters.json'));
env = record_environment(ctx);
codes = struct();
codes.run_localization_benchmark_m = local_sha256(fullfile(ctx.root,'run_localization_benchmark.m'));
codes.lsb_localize_m = local_sha256(fullfile(ctx.root,'lsb_localize.m'));
fx = fullfile(ctx.root,'fixture_synthetic_tests.m');
if isfile(fx), codes.fixture_synthetic_tests_m = local_sha256(fx); end
v = ver; names = string({v.Name});
hasOpt = any(contains(names,'Optimization Toolbox'));
assert(hasOpt,'M3 需要 Optimization Toolbox 的 lsqnonlin。');
frozen = struct();
frozen.protocol_id = "lsb-" + string(datestr(now,'yyyymmdd_HHMMSS'));
frozen.created = string(datestr(now,31));
frozen.study = "UWLD-Sim v0.1 单帧光斑定位盲测（5 m 既有模拟数据）";
frozen.dataset = struct('name',"UWLD-Sim v0.1",'root',string(ctx.dsRoot), ...
    'sha256_csv',string(P.sha),'sha256_csv_sha256',local_sha256(P.sha), ...
    'files',table2struct(shaT),'counters',counters);
frozen.splits = struct('train',"638000/638001/638002",'validation',"638003",'test',"638004", ...
    'test_only_one_independent_wave_seed',true);
frozen.coordinates = coord;
frozen.methods = struct();
frozen.methods.M0 = struct('method_id',"M0",'name',"固定光轴",'role',"几何对照", ...
    'pred_col0',coord.physical_origin_col0,'pred_row0',coord.physical_origin_row0);
frozen.methods.M1 = struct('method_id',"M1",'name',"MATLAB 峰值连通域质心", ...
    'config_id',"M1_default",'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06, ...
    'rule',"边带 8px 中位数背景；1.4826*MAD 稳健噪声；扣背景取正；阈值 max(4sd,0.06*峰值)；行优先峰值并列；峰值八连通域；正灰度加权质心；峰值未过阈值记失败");
selBrief = selT(:,{'method_id','config_id','n_valid','success_le_1px_count', ...
    'success_le_1px_rate','median_error_valid_px','rank','selected'});
frozen.methods.M2 = struct('method_id',"M2",'name',"全图阈值质心", ...
    'candidates',["M2_f06","M2_f10","M2_f20"],'winner_config_id',string(sel.winner_M2), ...
    'winner_peak_fraction',cfg_frac_from_id(sel.winner_M2), ...
    'border_pixels',8,'noise_sd_factor',4, ...
    'candidate_detail',table2struct(selBrief(selBrief.method_id=="M2",:)), ...
    'rule',"与 M1 相同的边带背景/稳健噪声/阈值规则；保留所有超过阈值的像素，按扣背景正灰度加权质心");
frozen.methods.M3 = struct('method_id',"M3",'name',"局部二维高斯拟合", ...
    'candidates',["M3_r6","M3_r9"],'winner_config_id',sel.winner_M3, ...
    'winner_roi_radius',cfg_roi_from_id(sel.winner_M3),'border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'optimizer',"lsqnonlin（Optimization Toolbox，trust-region-reflective）", ...
    'bounds',"幅度>=0；中心在 ROI 内；宽度>=0.5px 且<ROI 边长", ...
    'init',"峰值像素定 ROI，中心/幅度取 ROI 内扣背景峰值，宽度取扣背景正灰度二阶矩", ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0, ...
    'failure_rules',"未收敛、参数达到无效边界、中心不可用记失败；ROI 裁边记录并回填原图零基坐标");
frozen.methods.M3.candidate_detail = table2struct(selBrief(selBrief.method_id=="M3",:));
frozen.selection = struct('rule',string(sel.rule),'winner_M1',"M1_default", ...
    'winner_M2',sel.winner_M2,'winner_M3',sel.winner_M3, ...
    'detail',table2struct(selT),'selected_at',string(sel.selected_at));
frozen.failure_rules = ["peak_below_threshold";"empty_mask";"fit_not_converged";"invalid_center"; ...
    "invalid_parameters";"roi_too_small"];
frozen.statistics = struct('primary_denominator',"全部应评观测（test 900）", ...
    'success_thresholds_px',[1 2 5],'error_stats_scope',"只在有效预测上计算均值/中位数/RMSE/P95/最大值", ...
    'paired_rule',"按同一 observation_id 配对；共同有效帧上报告误差差值与样本数", ...
    'single_wave_seed_caveat',"test 只含一个独立波动种子 638004，9 组共享真值序列与部分噪声；只作该种子/几何/散射背景下的条件结果");
frozen.test_plan = struct('split',"test",'n_observations',900, ...
    'methods',["M0","M1","M2","M3"],'expected_predictions',3600, ...
    'groups',struct('by_dose',3,'by_level_dose',9,'per_group',100), ...
    'prediction_columns',["observation_id","frame_id","split","wave_seed","level","dose","frame0", ...
        "method_id","config_id","pred_col0","pred_row0","valid","failure_reason","runtime_ms"], ...
    'scoring_adds',["truth_col0","truth_row0","dx_px","dy_px","error_px","error_mm", ...
        "success_le_1px","success_le_2px","success_le_5px"]);
frozen.blind_procedure = struct( ...
    'input_table',"结果/input_index.csv（仅索引字段，无真值）", ...
    'inference_reads',"结果/input_index.csv + test 划分 MAT 的 camera_e + frozen_protocol.json", ...
    'inference_does_not_read',"labels.csv/manifest 真值列/clean_w/相邻帧", ...
    'freeze_before_test',true,'prediction_fingerprint',"结果/test_predictions_fingerprint.json", ...
    'score_after_predictions',true);
frozen.environment = struct('matlab_version',env.matlab_version,'matlab_release',env.matlab_release, ...
    'communications_toolbox',env.comm_toolbox,'optimization_toolbox',"有（lsqnonlin）", ...
    'git_head',env.git_head,'git_status_short',env.git_status, ...
    'which_uwld_localize',env.which_uwld_localize);
frozen.code = codes;
frozen.run_budget = struct('validation_observations',900,'test_observations',900, ...
    'test_methods',4,'test_predictions',3600,'selection_predictions',5400);
frozen.notes = ["本协议在读取任何 test 图像之前写入", ...
    "测试集揭晓后若发现程序错误：保留原结果、记录原因与更正版本，并整批复算受影响方法", ...
    "性能低于预期时保留本次盲测数值"];
write_json(P.freeze,frozen);
fp = struct();
fp.frozen_protocol_sha256 = local_sha256(P.freeze);
fp.frozen_protocol_bytes = dir(P.freeze).bytes;
fp.frozen_at = string(datestr(now,31));
fp.code = codes;
fp.dataset_sha256_csv_sha256 = local_sha256(P.sha);
fp.note = "指纹记录于 test 之前；test 阶段会重新校验本文件与代码指纹";
write_json(P.freezeFp,fp);
fprintf('frozen_protocol.json 已写：%s\n',fp.frozen_protocol_sha256);
fprintf('freeze 完成。\n');
end

function frac = cfg_frac_from_id(cid)
s = string(cid);
tok = regexp(s,'M2_f(\d+)','tokens','once');
assert(~isempty(tok),'无法解析 M2 配置 %s',s);
frac = str2double(tok{1})/100;
end

function roi = cfg_roi_from_id(cid)
s = string(cid);
tok = regexp(s,'M3_r(\d+)','tokens','once');
assert(~isempty(tok),'无法解析 M3 配置 %s',s);
roi = str2double(tok{1});
end
% =====================================================================
function phase_test(ctx)
fprintf('\n---- 阶段 test：盲测推理（只读输入索引与 test 相机帧） ----\n');
P = paths(ctx);
assert(isfile(P.freeze),'缺少 frozen_protocol.json；必须先运行 freeze。');
assert(isfile(P.freezeFp),'缺少 结果/freeze_fingerprint.json。');
fp = read_json(P.freezeFp);
freezeSha = local_sha256(P.freeze);
assert(strcmpi(freezeSha,string(fp.frozen_protocol_sha256)),'frozen_protocol.json 与冻结指纹不一致，拒绝测试。');
assert(strcmpi(local_sha256(fullfile(ctx.root,'run_localization_benchmark.m')), ...
    string(fp.code.run_localization_benchmark_m)),'驱动代码与冻结指纹不一致。');
assert(strcmpi(local_sha256(fullfile(ctx.root,'lsb_localize.m')), ...
    string(fp.code.lsb_localize_m)),'定位函数与冻结指纹不一致。');
frozen = read_json(P.freeze);
cfgs = final_configs(frozen);
coord = struct('physical_origin_col0',frozen.coordinates.physical_origin_col0, ...
    'physical_origin_row0',frozen.coordinates.physical_origin_row0);
idx = load_input_index(ctx);
testIdx = idx(idx.split=="test",:);
assert(height(testIdx)==900,'test 观测数应为 900，实际 %d',height(testIdx));
fprintf('test 观测 900，方法 4，预期预测 3600 条\n');
R = predict_rows(ctx,testIdx,cfgs,coord,true);
cols = ["observation_id","frame_id","split","wave_seed","level","dose","frame0", ...
    "method_id","config_id","pred_col0","pred_row0","valid","failure_reason","runtime_ms"];
R = R(:,cellstr(cols));
writetable(R,P.testPred,'Encoding','UTF-8');
predSha = local_sha256(P.testPred);
% 完整性检查
assert(height(R)==3600,'预测行数应为 3600，实际 %d',height(R));
methods = ["M0","M1","M2","M3"];
for m = methods
    sub = R(R.method_id==m,:);
    assert(height(sub)==900,'方法 %s 行数应为 900',m);
    for d = ["high","medium","low"]
        assert(nnz(sub.dose==d)==300,'方法 %s dose=%s 行数应为 300',m,d);
    end
    for lv = [0 3 6]
        for d = ["high","medium","low"]
            assert(nnz(sub.level==lv & sub.dose==d)==100,'方法 %s L%d/%s 行数应为 100',m,lv,d);
        end
    end
end
pairs = R.observation_id + "|" + R.method_id;
assert(numel(unique(pairs))==height(R),'observation_id × method_id 存在重复。');
fpPred = struct();
fpPred.test_predictions_file = "test_predictions.csv";
fpPred.sha256 = predSha;
fpPred.bytes = dir(P.testPred).bytes;
fpPred.rows = height(R);
fpPred.written_at = string(datestr(now,31));
fpPred.frozen_protocol_sha256 = freezeSha;
fpPred.code = fp.code;
fpPred.labels_read_in_this_phase = false;
fpPred.blind_rule = "预测阶段只读取 结果/input_index.csv（无真值列）与 test 划分 MAT 的 camera_e；不读 labels.csv 真值、clean_w 或相邻帧";
write_json(P.predFp,fpPred);
fprintf('盲测预测已写出并记录指纹：%s（%d 字节）\n',predSha,fpPred.bytes);
fprintf('test 完成。\n');
end

% =====================================================================
function phase_score(ctx)
fprintf('\n---- 阶段 score：读取真值并逐行评分 ----\n');
P = paths(ctx);
assert(isfile(P.predFp),'缺少 结果/test_predictions_fingerprint.json；评分必须在预测之后。');
assert(isfile(P.testPred),'缺少 test_predictions.csv。');
fpPred = read_json(P.predFp);
predShaNow = local_sha256(P.testPred);
assert(strcmpi(predShaNow,string(fpPred.sha256)),'test_predictions.csv 与预测指纹不一致。');
assert(strcmpi(local_sha256(P.freeze),string(fpPred.frozen_protocol_sha256)),'frozen_protocol.json 与预测指纹不一致。');
R = read_csv(P.testPred);
R.valid = logical(R.valid);
S = add_truth(ctx,R);
scoreCols = ["observation_id","frame_id","split","wave_seed","level","dose","frame0", ...
    "method_id","config_id","pred_col0","pred_row0","valid","failure_reason","runtime_ms", ...
    "truth_col0","truth_row0","truth_x_m","truth_y_m","dx_px","dy_px","error_px","error_mm", ...
    "success_le_1px","success_le_2px","success_le_5px"];
S = S(:,cellstr(scoreCols));
writetable(S,P.testScores,'Encoding','UTF-8');
coord = read_json(P.coord);
fpScore = struct();
fpScore.test_scores_file = "test_scores.csv";
fpScore.sha256 = local_sha256(P.testScores);
fpScore.bytes = dir(P.testScores).bytes;
fpScore.rows = height(S);
fpScore.scored_at = string(datestr(now,31));
fpScore.predictions_sha256 = string(fpPred.sha256);
fpScore.frozen_protocol_sha256 = string(fpPred.frozen_protocol_sha256);
fpScore.labels_sha256 = local_sha256(P.labels);
fpScore.pixel_pitch_mm = coord.pixel_pitch_mm;
fpScore.scoring_reads = "labels.csv 的 truth_col0/truth_row0（预测 CSV 写出并记录指纹之后才读取）";
write_json(P.scoreFp,fpScore);
fprintf('评分完成：%d 行，%d 字节；%s\n',height(S),fpScore.bytes,fpScore.sha256);
for m = ["M0","M1","M2","M3"]
    sub = S(S.method_id==m,:);
    fprintf('  %s：有效 %d/900，<=1px %d，<=2px %d，<=5px %d\n',m,nnz(sub.valid), ...
        nnz(sub.success_le_1px),nnz(sub.success_le_2px),nnz(sub.success_le_5px));
end
fprintf('score 完成。\n');
end

% =====================================================================
function phase_summary(ctx)
fprintf('\n---- 阶段 summary：总表、信号档表、9 个细分组与配对比较 ----\n');
P = paths(ctx);
assert(isfile(P.testScores),'缺少 test_scores.csv。');
S = read_csv(P.testScores);
S.valid = logical(S.valid);
S.success_le_1px = logical(S.success_le_1px);
S.success_le_2px = logical(S.success_le_2px);
S.success_le_5px = logical(S.success_le_5px);
coord = read_json(P.coord);
methods = ["M0","M1","M2","M3"];
labels = ["high","medium","low"];
defs = {};
defs{end+1} = struct('group_type',"all",'group_label',"全部");
defs{end+1} = struct('group_type',"dose",'group_label',"dose=high",'dose',"high");
defs{end+1} = struct('group_type',"dose",'group_label',"dose=medium",'dose',"medium");
defs{end+1} = struct('group_type',"dose",'group_label',"dose=low",'dose',"low");
for lv = [0 3 6]
    defs{end+1} = struct('group_type',"level",'group_label',"level="+string(lv),'level',lv); %#ok<AGROW>
    for d = labels
        defs{end+1} = struct('group_type',"level_dose",'group_label',"L"+string(lv)+"_"+d, ...
            'level',lv,'dose',d); %#ok<AGROW>
    end
end
rows = struct('group_type',{},'group_label',{},'method_id',{},'config_id',{}, ...
    'n_expected',{},'n_valid',{},'n_fail',{}, ...
    'success_le_1px_count',{},'success_le_2px_count',{},'success_le_5px_count',{}, ...
    'success_le_1px_rate',{},'success_le_2px_rate',{},'success_le_5px_rate',{}, ...
    'median_error_valid_px',{},'mean_error_valid_px',{},'rmse_valid_px',{}, ...
    'p95_error_valid_px',{},'max_error_valid_px',{}, ...
    'fail_peak_below_threshold',{},'fail_empty_mask',{},'fail_fit_not_converged',{}, ...
    'fail_invalid_center',{},'fail_invalid_parameters',{},'fail_roi_too_small',{},'fail_other',{}, ...
    'runtime_median_ms',{},'runtime_p95_ms',{});
for gi = 1:numel(defs)
    def = defs{gi};
    mask = true(height(S),1);
    if isfield(def,'dose'), mask = mask & S.dose==def.dose; end
    if isfield(def,'level'), mask = mask & S.level==def.level; end
    for m = methods
        sub = S(mask & S.method_id==m,:);
        r = struct();
        r.group_type = def.group_type; r.group_label = def.group_label;
        r.method_id = m; r.config_id = sub.config_id(1);
        r.n_expected = height(sub); r.n_valid = nnz(sub.valid); r.n_fail = r.n_expected-r.n_valid;
        r.success_le_1px_count = nnz(sub.success_le_1px);
        r.success_le_2px_count = nnz(sub.success_le_2px);
        r.success_le_5px_count = nnz(sub.success_le_5px);
        r.success_le_1px_rate = r.success_le_1px_count/r.n_expected;
        r.success_le_2px_rate = r.success_le_2px_count/r.n_expected;
        r.success_le_5px_rate = r.success_le_5px_count/r.n_expected;
        e = sub.error_px(sub.valid);
        if isempty(e)
            r.median_error_valid_px = NaN; r.mean_error_valid_px = NaN; r.rmse_valid_px = NaN;
            r.p95_error_valid_px = NaN; r.max_error_valid_px = NaN;
        else
            r.median_error_valid_px = median(e);
            r.mean_error_valid_px = mean(e);
            r.rmse_valid_px = sqrt(mean(e.^2));
            r.p95_error_valid_px = prctile_local(e,95);
            r.max_error_valid_px = max(e);
        end
        reasons = string(sub.failure_reason(~sub.valid));
        r.fail_peak_below_threshold = nnz(reasons=="peak_below_threshold");
        r.fail_empty_mask = nnz(reasons=="empty_mask");
        r.fail_fit_not_converged = nnz(reasons=="fit_not_converged");
        r.fail_invalid_center = nnz(reasons=="invalid_center");
        r.fail_invalid_parameters = nnz(reasons=="invalid_parameters");
        r.fail_roi_too_small = nnz(reasons=="roi_too_small");
        r.fail_other = nnz(~ismember(reasons,["peak_below_threshold","empty_mask", ...
            "fit_not_converged","invalid_center","invalid_parameters","roi_too_small"]));
        rt = sub.runtime_ms; rt = rt(isfinite(rt));
        if isempty(rt)
            r.runtime_median_ms = NaN; r.runtime_p95_ms = NaN;
        else
            r.runtime_median_ms = median(rt); r.runtime_p95_ms = prctile_local(rt,95);
        end
        rows(end+1) = r; %#ok<AGROW>
    end
end
Sum = struct2table(rows);
writetable(Sum,fullfile(ctx.root,'test_summary.csv'),'Encoding','UTF-8');
writetable(Sum(Sum.group_type=="all",:),fullfile(ctx.root,'结果','test_summary_all.csv'),'Encoding','UTF-8');
writetable(Sum(Sum.group_type=="dose",:),fullfile(ctx.root,'结果','test_summary_by_dose.csv'),'Encoding','UTF-8');
writetable(Sum(Sum.group_type=="level_dose",:),fullfile(ctx.root,'结果','test_summary_by_level_dose.csv'),'Encoding','UTF-8');
% ---- 配对比较（同一 observation_id） ----
pairs = ["M0","M1";"M0","M2";"M0","M3";"M1","M2";"M1","M3";"M2","M3"];
prow = struct('pair',{},'group_type',{},'group_label',{},'n_expected',{},'n_pair_both_valid',{}, ...
    'success_le_1px_count_A',{},'success_le_1px_count_B',{}, ...
    'success_le_1px_rate_A',{},'success_le_1px_rate_B',{}, ...
    'median_error_valid_A_px',{},'median_error_valid_B_px',{}, ...
    'median_error_diff_px',{},'mean_error_diff_px',{},'rmse_error_diff_px',{}, ...
    'n_both_success_le_1px',{},'n_A_only_success_le_1px',{},'n_B_only_success_le_1px',{});
for gi = 1:numel(defs)
    def = defs{gi};
    mask = true(height(S),1);
    if isfield(def,'dose'), mask = mask & S.dose==def.dose; end
    if isfield(def,'level'), mask = mask & S.level==def.level; end
    for pi = 1:size(pairs,1)
        mA = pairs(pi,1); mB = pairs(pi,2);
        TA = S(mask & S.method_id==mA,:); TB = S(mask & S.method_id==mB,:);
        TA = sortrows(TA,'observation_id'); TB = sortrows(TB,'observation_id');
        assert(isequal(TA.observation_id,TB.observation_id),'配对 observation_id 不一致：%s/%s',mA,mB);
        r = struct();
        r.pair = mA+"/"+mB; r.group_type = def.group_type; r.group_label = def.group_label;
        r.n_expected = height(TA);
        both = TA.valid & TB.valid;
        r.n_pair_both_valid = nnz(both);
        r.success_le_1px_count_A = nnz(TA.success_le_1px);
        r.success_le_1px_count_B = nnz(TB.success_le_1px);
        r.success_le_1px_rate_A = r.success_le_1px_count_A/r.n_expected;
        r.success_le_1px_rate_B = r.success_le_1px_count_B/r.n_expected;
        r.median_error_valid_A_px = median(TA.error_px(TA.valid));
        r.median_error_valid_B_px = median(TB.error_px(TB.valid));
        if nnz(both)==0
            r.median_error_diff_px = NaN; r.mean_error_diff_px = NaN; r.rmse_error_diff_px = NaN;
        else
            d = TB.error_px(both) - TA.error_px(both);
            r.median_error_diff_px = median(d);
            r.mean_error_diff_px = mean(d);
            r.rmse_error_diff_px = sqrt(mean(d.^2));
        end
        r.n_both_success_le_1px = nnz(TA.success_le_1px & TB.success_le_1px);
        r.n_A_only_success_le_1px = nnz(TA.success_le_1px & ~TB.success_le_1px);
        r.n_B_only_success_le_1px = nnz(~TA.success_le_1px & TB.success_le_1px);
        prow(end+1) = r; %#ok<AGROW>
    end
end
PairT = struct2table(prow);
writetable(PairT,fullfile(ctx.root,'paired_comparison.csv'),'Encoding','UTF-8');
fprintf('已写 test_summary.csv（%d 行）与 paired_comparison.csv（%d 行）\n',height(Sum),height(PairT));
disp(Sum(Sum.group_type=="all",["method_id","n_expected","n_valid","success_le_1px_rate", ...
    "median_error_valid_px","p95_error_valid_px","fail_peak_below_threshold","fail_fit_not_converged"]));
fprintf('summary 完成。\n');
end

% =====================================================================
function phase_figures(ctx)
fprintf('\n---- 阶段 figures：中文图 ----\n');
P = paths(ctx);
S = read_csv(P.testScores);
S.valid = logical(S.valid);
S.success_le_1px = logical(S.success_le_1px);
S.success_le_2px = logical(S.success_le_2px);
S.success_le_5px = logical(S.success_le_5px);
coord = read_json(P.coord);
figDir = fullfile(ctx.root,'图');
font = 'Microsoft YaHei';
methods = ["M0","M1","M2","M3"];
methodLabels = ["固定光轴","峰值连通域质心","全图阈值质心","局部二维高斯拟合"];
doses = ["high","medium","low"];
doseLabels = ["高信号 high","中信号 medium","低信号 low"];
colors = [0.50 0.50 0.50; 0.00 0.45 0.74; 0.85 0.33 0.10; 0.47 0.67 0.19];
% ---------- 图1：成功率 × 方法 × 信号档 ----------
fig = figure('Visible','off','Color','w','Position',[50 50 1380 1020]);
tl = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
thr = [1 2 5];
for t = 1:3
    ax = nexttile(tl); hold(ax,'on'); box(ax,'on'); grid(ax,'on');
    Y = NaN(3,4); N = strings(3,4);
    for i = 1:3
        for m = 1:4
            sub = S(S.dose==doses(i) & S.method_id==methods(m),:);
            cnt = nnz(sub.(sprintf('success_le_%dpx',thr(t))));
            Y(i,m) = cnt/height(sub);
            N(i,m) = sprintf('%d/%d',cnt,height(sub));
        end
    end
    b = bar(ax,1:3,Y,.78);
    for m = 1:4
        b(m).FaceColor = colors(m,:);
    end
    for i = 1:3
        for m = 1:4
            text(ax,i-0.27+(m-1)*0.18,Y(i,m)+0.015, ...
                {sprintf('%.1f%%',100*Y(i,m)); char(N(i,m))}, ...
                'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',7);
        end
    end
    set(ax,'XTick',1:3,'XTickLabel',doseLabels);
    ylim(ax,[0 1.12]); ylabel(ax,sprintf('成功率（误差 ≤ %d px）',thr(t)));
    legend(ax,cellstr(methodLabels),'Location','northoutside','Orientation','horizontal');
    if t == 1, title(ax,'分母为全部 900 个应评观测（每档 300）'); end
end
title(tl,'图1  UWLD-Sim v0.1 盲测（test，单波动种子 638004）：四方法成功率与失败计数');
set(findall(fig,'-property','FontName'),'FontName',font);
exportgraphics(fig,fullfile(figDir,'图1_成功率_方法x信号档.png'),'Resolution',160);
close(fig);
% ---------- 图2：误差分布（仅有效预测） ----------
fig = figure('Visible','off','Color','w','Position',[50 50 1380 880]);
tl = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
ax1 = nexttile(tl); hold(ax1,'on'); box(ax1,'on'); grid(ax1,'on');
for m = 1:4
    e = S.error_px(S.method_id==methods(m) & S.valid);
    e = sort(e(isfinite(e)));
    if isempty(e), continue; end
    x = e; y = (1:numel(e)).'/numel(e);
    stairs(ax1,x,y,'LineWidth',1.4,'Color',colors(m,:),'DisplayName',methodLabels(m));
end
set(ax1,'XScale','log','XLim',[0.01 50],'YLim',[0 1]);
xlabel(ax1,'误差（px，对数轴；仅有效预测）'); ylabel(ax1,'经验累积分布 ECDF');
title(ax1,'有效预测误差分布（失败行不计入本图，单独见 图1 与 test_summary.csv）');
legend(ax1,'Location','southeast');
ax2 = nexttile(tl); hold(ax2,'on'); box(ax2,'on'); grid(ax2,'on');
for m = 1:4
    med = NaN(1,3); q25 = NaN(1,3); q75 = NaN(1,3);
    for i = 1:3
        e = S.error_px(S.dose==doses(i) & S.method_id==methods(m) & S.valid);
        if isempty(e), continue; end
        med(i) = median(e); q25(i) = prctile_local(e,25); q75(i) = prctile_local(e,75);
    end
    errorbar(ax2,1:3,med,med-q25,q75-med,'o-','LineWidth',1.2,'MarkerSize',6, ...
        'Color',colors(m,:),'DisplayName',methodLabels(m));
end
set(ax2,'XTick',1:3,'XTickLabel',doseLabels,'YScale','log');
xlabel(ax2,'信号档'); ylabel(ax2,'误差中位数与 IQR（px，对数轴；仅有效预测）');
title(ax2,'各信号档有效预测误差：点=中位数，须=IQR（P25–P75）');
legend(ax2,'Location','northwest');
title(tl,'图2  误差分布：失败率见 图1，误差统计只在有效预测上计算');
set(findall(fig,'-property','FontName'),'FontName',font);
exportgraphics(fig,fullfile(figDir,'图2_误差分布.png'),'Resolution',160);
close(fig);
% ---------- 图3：同帧四方法叠加示例（每个信号档一帧） ----------
idx = load_input_index(ctx);
testIdx = idx(idx.split=="test",:);
fig = figure('Visible','off','Color','w','Position',[40 40 1450 620]);
tl = tiledlayout(fig,1,3,'TileSpacing','compact','Padding','compact');
picked = strings(3,1);
for i = 1:3
    cand = testIdx(testIdx.dose==doses(i) & testIdx.level==6 & testIdx.wave_seed==638004,:);
    bestRow = [];
    for j = 1:height(cand)
        obs = cand.observation_id(j);
        sub = S(S.observation_id==obs,:);
        if all(sub.valid)
            errSum = sum(sub.error_px);
            if isempty(bestRow) || errSum < bestRow.errSum
                bestRow = struct('obs',obs,'errSum',errSum,'row',j);
            end
        end
    end
    assert(~isempty(bestRow),'信号档 %s 缺少四方法均有效的示例帧。',doses(i));
    obsRow = cand(bestRow.row,:);
    picked(i) = obsRow.observation_id;
    matPath = fullfile(ctx.dsRoot,char(obsRow.mat_file));
    mf = matfile(matPath);
    img = double(mf.camera_e(:,:,double(obsRow.mat_frame1),double(obsRow.mat_dose1)));
    ax = nexttile(tl); hold(ax,'on');
    imagesc(ax,img); axis(ax,'image'); colormap(ax,'gray'); colorbar(ax);
    sub = S(S.observation_id==obsRow.observation_id,:);
    truth = [sub.truth_col0(1), sub.truth_row0(1)];
    plot(ax,truth(1)+1,truth(2)+1,'w+','MarkerSize',14,'LineWidth',1.8);
    for m = 1:4
        r = sub(sub.method_id==methods(m),:);
        if r.valid
            plot(ax,r.pred_col0+1,r.pred_row0+1,'o','MarkerSize',8, ...
                'MarkerEdgeColor',colors(m,:),'LineWidth',1.6);
        end
    end
    shortFile = string(obsRow.mat_file);
    shortFile = regexprep(shortFile,'^sequences/','');
    title(ax,sprintf('%s · 信号档 %s · 帧 %d（mat_frame1=%d）\n误差 px：M0 %.2f | M1 %.2f | M2 %.2f | M3 %.2f', ...
        shortFile,char(doseLabels(i)),double(obsRow.frame0),double(obsRow.mat_frame1), ...
        sub.error_px(sub.method_id=="M0"),sub.error_px(sub.method_id=="M1"), ...
        sub.error_px(sub.method_id=="M2"),sub.error_px(sub.method_id=="M3")), ...
        'Interpreter','none','FontSize',9,'FontWeight','normal');
    xlabel(ax,'列 col0（图像坐标 = 零基+1）'); ylabel(ax,'行 row0（图像坐标 = 零基+1）');
end
title(tl,'图3  同帧四方法叠加示例（每个信号档取四方法均有效的帧；误差单位 px）');
set(findall(fig,'-property','FontName'),'FontName',font);
exportgraphics(fig,fullfile(figDir,'图3_同帧叠加示例.png'),'Resolution',160);
close(fig);
fprintf('示例帧：%s\n',strjoin(picked,' | '));
% ---------- 图4：低信号失败/最大误差实例 ----------
low = S(S.dose=="low" & S.method_id~="M0",:);
fails = low(~low.valid,:);
q = struct();
if ~isempty(fails)
    q.obs = fails.observation_id(1);
    q.kind = "failure";
else
    allLow = S(S.dose=="low",:);
    [~,ixMax] = max(allLow.error_px);
    q.obs = allLow.observation_id(ixMax);
    q.kind = "max_error";
end
obsRow = testIdx(testIdx.observation_id==q.obs,:);
if height(obsRow)>1, obsRow = obsRow(1,:); end
matPath = fullfile(ctx.dsRoot,char(obsRow.mat_file));
mf = matfile(matPath);
img = double(mf.camera_e(:,:,double(obsRow.mat_frame1),double(obsRow.mat_dose1)));
fig = figure('Visible','off','Color','w','Position',[50 50 900 760]);
ax = axes(fig); hold(ax,'on');
imagesc(ax,img); axis(ax,'image'); colormap(ax,'gray'); colorbar(ax);
sub = S(S.observation_id==q.obs,:);
truth = [sub.truth_col0(1), sub.truth_row0(1)];
plot(ax,truth(1)+1,truth(2)+1,'w+','MarkerSize',16,'LineWidth',2);
for m = 1:4
    r = sub(sub.method_id==methods(m),:);
    if r.valid
        plot(ax,r.pred_col0+1,r.pred_row0+1,'o','MarkerSize',9, ...
            'MarkerEdgeColor',colors(m,:),'LineWidth',1.8);
    else
        text(ax,truth(1)+1,truth(2)+1-12,sprintf('%s 失败：%s',methodLabels(m),char(r.failure_reason)), ...
            'Color',colors(m,:),'FontSize',9,'HorizontalAlignment','center','BackgroundColor','w');
    end
end
shortFile = regexprep(string(obsRow.mat_file),'^sequences/','');
eM = sub.error_px(sub.method_id=="M0"); e1 = sub.error_px(sub.method_id=="M1");
e2 = sub.error_px(sub.method_id=="M2"); e3 = sub.error_px(sub.method_id=="M3");
title(ax,sprintf('图4  低信号档示例（%s）：%s · 帧 %d · mat_frame1=%d\n误差 px：M0 %.2f | M1 %.2f | M2 %.2f | M3 %.2f（图内白+为整窗真值）', ...
    char(ternary(q.kind=="failure","定位失败实例","最大误差实例")), ...
    shortFile,double(obsRow.frame0),double(obsRow.mat_frame1),eM,e1,e2,e3), ...
    'Interpreter','none','FontSize',10,'FontWeight','normal');
xlabel(ax,'列 col0（图像坐标 = 零基+1）'); ylabel(ax,'行 row0（图像坐标 = 零基+1）');
legend(ax,{'真值（整窗质心）','M0 固定光轴','M1 峰值连通域','M2 全图阈值','M3 高斯拟合'}, ...
    'Location','southeastoutside');
set(findall(fig,'-property','FontName'),'FontName',font);
exportgraphics(fig,fullfile(figDir,'图4_低信号失败与最大误差示例.png'),'Resolution',160);
close(fig);
% ---------- 图5：运行时间 ----------
fig = figure('Visible','off','Color','w','Position',[50 50 1000 560]);
ax = axes(fig); hold(ax,'on'); box(ax,'on'); grid(ax,'on');
medT = NaN(1,4); p95T = NaN(1,4); nT = NaN(1,4);
for m = 1:4
    rt = S.runtime_ms(S.method_id==methods(m));
    rt = rt(isfinite(rt));
    if isempty(rt), continue; end
    medT(m) = median(rt); p95T(m) = prctile_local(rt,95); nT(m) = numel(rt);
end
b = bar(ax,1:4,medT,.6,'FaceColor',[.55 .55 .55]);
for m = 1:4
    plot(ax,[m m],[medT(m) p95T(m)],'k-','LineWidth',1.2);
    plot(ax,m,p95T(m),'kv','MarkerFaceColor','k','MarkerSize',6);
    text(ax,m,max(medT(m),p95T(m))*1.08,sprintf('中位 %.2f ms\nP95 %.2f ms',medT(m),p95T(m)), ...
        'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',8);
end
set(ax,'XTick',1:4,'XTickLabel',methodLabels);
ylabel(ax,'定位调用耗时（ms，不含读盘；已预热）');
title(ax,'图5  运行时间（中位数与 P95；test 900 个观测/方法）');
set(findall(fig,'-property','FontName'),'FontName',font);
exportgraphics(fig,fullfile(figDir,'图5_运行时间.png'),'Resolution',160);
close(fig);
fprintf('图已写出：%d 张\n',numel(dir(fullfile(figDir,'*.png'))));
fprintf('figures 完成。\n');
end

function q = prctile_local(x,p)
x = sort(double(x(:)));
x = x(isfinite(x));
if isempty(x), q = NaN; return; end
n = numel(x);
if n == 1, q = x(1); return; end
r = (p/100)*(n-1)+1;
lo = floor(r); hi = ceil(r);
if lo == hi
    q = x(lo);
else
    q = x(lo) + (r-lo)*(x(hi)-x(lo));
end
end

