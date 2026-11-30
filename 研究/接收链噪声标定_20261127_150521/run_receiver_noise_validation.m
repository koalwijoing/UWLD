function run_receiver_noise_validation(mode)
%RUN_RECEIVER_NOISE_VALIDATION 2026AFC0611 第 1–3 步驱动脚本（10 m 主工况 + 5 m 对照汇总）。
% 用法（在本轮目录 E:/UWLD/研究/接收链噪声标定_20261127_150521 下）：
%   matlab -batch "addpath('E:/UWLD','-begin'); run_receiver_noise_validation"            % 全部
%   matlab -batch "addpath('E:/UWLD','-begin'); run_receiver_noise_validation('step1')"   % 只跑旧档精确回归
%   matlab -batch "addpath('E:/UWLD','-begin'); run_receiver_noise_validation('10m')"     % 只跑 10 m 主工况与方法对照
%   matlab -batch "addpath('E:/UWLD','-begin'); run_receiver_noise_validation('summary')" % 只重算汇总与图（含 5 m CSV）
% 依赖：同目录 rnv_measure_methods.m、protocol.json。
% 已知环境记录：MATLAB -batch 退出清理阶段偶发 access violation（libmwcustom_holes_factory.dll），
% 发生在全部输出写完之后；以 work/DONE_<mode>.txt 与日志中的 ALL_DONE 判断计算是否完成。
arguments
    mode (1,1) string {mustBeMember(mode,["all","step1","10m","summary"])} = "all"
end
root = fileparts(mfilename('fullpath'));
addpath(root,'-begin');
addpath('E:\UWLD','-begin');
for d = ["结果","日志","图","work"]
    if ~isfolder(fullfile(root,d)), mkdir(fullfile(root,d)); end
end
P = read_protocol(fullfile(root,'protocol.json'));
stamp = datestr(now,'yyyymmdd_HHMMSS');
diary(char(fullfile(root,'日志',sprintf('run_%s_%s.log',mode,stamp))));
diaryCleanup = onCleanup(@() diary('off')); %#ok<NASGU>
fprintf('==== run_receiver_noise_validation mode=%s ====\n', mode);
fprintf('MATLAB %s | 开始 %s\n', version, datestr(now,'yyyy-mm-dd HH:MM:SS'));
record_environment(root,P);
switch mode
    case "step1"
        step1_regression(root,P);
    case "10m"
        step2_10m(root,P);
    case "summary"
        make_summary(root,P);
    case "all"
        step1_regression(root,P);
        step2_10m(root,P);
        make_summary(root,P);
end
fid = fopen(fullfile(root,'work',sprintf('DONE_%s.txt',mode)),'w');
fprintf(fid,'%s\n',datestr(now,'yyyy-mm-dd HH:MM:SS'));
fclose(fid);
fprintf('ALL_DONE %s\n', datestr(now,'yyyy-mm-dd HH:MM:SS'));
end

% =====================================================================
function P = read_protocol(path)
fid = fopen(path,'r','n','UTF-8');
assert(fid>0,'无法读取 protocol.json：%s',path);
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
txt = fread(fid,[1 inf],'*char');
P = jsondecode(txt);
end

function it = get_input(P,id)
items = P.inputs;
if isstruct(items), items = num2cell(items); end
it = [];
for k = 1:numel(items)
    if strcmpi(string(items{k}.id),string(id))
        it = items{k};
        return
    end
end
assert(~isempty(it),'protocol.json 中缺少输入 %s。',string(id));
end

% =====================================================================
function record_environment(root,P)
fprintf('\n---- 环境与输入核对 ----\n');
v = ver('comm');
commVersion = "";
if ~isempty(v), commVersion = string(v.Version); end
fprintf('MATLAB %s (%s)；Communications Toolbox %s\n', version, version('-release'), commVersion);
assert(~isempty(which('dvbs2ldpc')),'未找到 Communications Toolbox 的 dvbs2ldpc。');
pReplay = which('uwld_replay_ook');
pLdpc = which('uwld_replay_ook_ldpc');
pSession = which('uwld_receiver_session');
pLoad = which('uwld_load_results');
pTrack = which('uwld_tracking');
fprintf('uwld_replay_ook        -> %s\n', pReplay);
fprintf('uwld_replay_ook_ldpc   -> %s\n', pLdpc);
fprintf('uwld_receiver_session  -> %s\n', pSession);
assert(strcmpi(pReplay,'E:\UWLD\uwld_replay_ook.m'),'生产回放函数不在工作区基准位置。');
assert(strcmpi(pLdpc,'E:\UWLD\uwld_replay_ook_ldpc.m'),'LDPC 回放函数不在工作区基准位置。');
assert(strcmpi(pSession,'E:\UWLD\uwld_receiver_session.m'),'接收会话函数不在工作区基准位置。');
[st,gitHead] = system('git -C "E:/UWLD" rev-parse HEAD');
assert(st==0,'无法读取 git HEAD。');
gitHead = strtrim(string(gitHead));
fprintf('git HEAD: %s（冻结 %s）\n', gitHead, string(P.environment.git_head));
assert(strcmpi(gitHead,string(P.environment.git_head)),'git HEAD 与 protocol.json 冻结值不一致。');
[~,gitStatus] = system('git -C "E:/UWLD" status --short');
fid = fopen(fullfile(root,'日志','环境核对.txt'),'w','n','UTF-8');
fprintf(fid,'MATLAB: %s (%s)\n', version, version('-release'));
fprintf(fid,'Communications Toolbox: %s\n', commVersion);
fprintf(fid,'uwld_replay_ook: %s\n', pReplay);
fprintf(fid,'uwld_replay_ook_ldpc: %s\n', pLdpc);
fprintf(fid,'uwld_receiver_session: %s\n', pSession);
fprintf(fid,'uwld_load_results: %s\n', pLoad);
fprintf(fid,'uwld_tracking: %s\n', pTrack);
fprintf(fid,'git HEAD: %s\n', gitHead);
fprintf(fid,'git status --short:\n%s\n', gitStatus);
fclose(fid);
fidHash = fopen(fullfile(root,'日志','输入指纹核对.csv'),'w','n','UTF-8');
fprintf(fidHash,'id,path,expected_sha256,actual_sha256,match\n');
failed = strings(0,1);
items = P.inputs;
if isstruct(items), items = num2cell(items); end
for k = 1:numel(items)
    it = items{k};
    if ~isfield(it,'sha256') || isempty(it.sha256), continue; end
    p = char(it.path);
    actual = "";
    if isfile(p), actual = local_sha256(p); end
    expected = upper(string(it.sha256));
    match = strlength(actual)>0 && strcmp(actual,expected);
    if ~match, failed(end+1,1) = string(it.id); end %#ok<AGROW>
    fprintf('输入 %-24s %s\n', string(it.id), char(ternary(match,"OK","不匹配或缺失")));
    fprintf(fidHash,'%s,"%s",%s,%s,%d\n', string(it.id), p, expected, actual, match);
end
fclose(fidHash);
if ~isempty(failed)
    warning('以下输入 SHA256 未通过核对：%s', strjoin(cellstr(failed), ', '));
end
end

function out = ternary(cond,a,b)
if cond, out = a; else, out = b; end
end

function h = local_sha256(path)
% Windows certutil 计算文件 SHA256（大写十六进制；失败返回 ""）。
h = "";
[status,out] = system(sprintf('certutil -hashfile "%s" SHA256', char(path)));
if status~=0, return; end
tok = regexp(out,'[0-9A-Fa-f]{64}','match','once');
if ~isempty(tok), h = upper(string(tok)); end
end

% =====================================================================
function step1_regression(root,P)
fprintf('\n---- 第 1 步：10 m 旧档精确回归 ----\n');
fd = fullfile(root,'结果');
matPath = char(get_input(P,'archive_10m').path);
assert(isfile(matPath),'旧档 MAT 不存在：%s',matPath);
archiveDir = fileparts(matPath);
fprintf('归档目录：%s\n', archiveDir);
runs = uwld_load_results(string(archiveDir));
assert(isscalar(runs),'旧档 runs 数量异常。');
r = runs{1};
fprintf('归档参数：distance=%g m，fps=%g，input_w=%g W，waist=%g m\n', ...
    r.parameters.distance_m, r.parameters.fps, r.parameters.input_w, r.parameters.waist_m);
fprintf('wave_seeds=%s，aperture_radii_m=%s\n', mat2str(r.wave_seeds(:).'), mat2str(r.aperture_radii_m(:).',10));
t0 = tic;
s = uwld_receiver_session(r,1,"medium");
fprintf('接收会话建立耗时 %.1f s\n', toc(t0));
% ---- 1.1 帧掩码与原始帧号 ----
nFrame = numel(s.frame0);
nInc = nnz(s.included);
excFrame = find(~s.included).'-1;
assert(nFrame==100,'帧数应为 100，实际 %d',nFrame);
assert(nInc==P.step1_regression.expected_common_frames,'共同有效帧应为 %d，实际 %d',P.step1_regression.expected_common_frames,nInc);
assert(isequal(excFrame,[0 1 43 44]),'排除帧应为 0、1、43、44，实际 %s',mat2str(excFrame));
sel = s.rows(string(s.rows.method)=="previous" & abs(s.rows.radius_m-3e-3)<1e-12,:);
assert(height(sel)==nFrame,'逐帧记录数量异常。');
reason = string(sel.method_exclusion_reason(:));
nWarm = nnz(reason=="warmup");
nOutPrev = nnz(reason=="aperture_outside_window");
framesOut = false(nFrame,1);
for f = 1:nFrame
    rr = s.rows(s.rows.frame==f-1,:);
    framesOut(f) = any(string(rr.method_exclusion_reason)=="aperture_outside_window");
end
nFrameOut = nnz(framesOut);
assert(nFrameOut==2 && isequal(find(framesOut).'-1,[43 44]),'孔径越界帧应为 43、44。');
fprintf('排除原因：warmup=%d 帧（上一帧保持）；孔径越界帧 %d 个（帧 %s），其中上一帧保持方法越界 %d 帧\n', ...
    nWarm,nFrameOut,mat2str(find(framesOut).'-1),nOutPrev);
assert(nWarm==2,'warmup 帧数应为 2。');
assert(nFrameOut==2,'孔径越界帧数应为 2。');
% ---- 1.2 历史未编码回放 ----
o = s.ook;
expErr = P.step1_regression.expected_legacy_errors_2uA;
expVec = [expErr.fixed; expErr.previous; expErr.velocity];
actVec = double(o.total_errors(:));
for m = 1:3
    fprintf('历史未编码回放 · %-8s 误码 %d（期望 %d）\n', string(s.methods(m)), actVec(m), expVec(m));
    assert(actVec(m)==expVec(m),'%s 方法历史误码数不符。',string(s.methods(m)));
end
assert(double(o.total_payload_bits)==P.step1_regression.expected_bits_per_method,'每方法载荷比特不符。');
assert(double(o.payload_bits)==39872,'每帧载荷比特应为 39872。');
% ---- 1.3 功率口径 ----
pPrev = reshape(s.power_w(:,2,1),[],1);
pin = pPrev(s.included);
pExp = P.step1_regression.expected_prev3mm_power_uW;
fprintf('3 mm 上一帧保持“1”电平功率：最小 %.6f µW，均值 %.6f µW，最大 %.6f µW（方案 %.3f / %.3f / %.3f）\n', ...
    min(pin)*1e6, mean(pin)*1e6, max(pin)*1e6, pExp.min, pExp.mean, pExp.max);
assert(abs(min(pin)*1e6-pExp.min)<1e-3 && abs(mean(pin)*1e6-pExp.mean)<1e-3 && abs(max(pin)*1e6-pExp.max)<1e-3,'功率统计与方案期望不符。');
% ---- legacy_regression.csv ----
fid = fopen(fullfile(fd,'legacy_regression.csv'),'w','n','UTF-8');
fprintf(fid,'check,expected,actual,unit,pass\n');
wrowc(fid,'frames_included',"96",string(nInc),"frame",nInc==96);
wrowc(fid,'frames_excluded',"4",string(nFrame-nInc),"frame",nFrame-nInc==4);
wrowc(fid,'excluded_frame0',"0;1;43;44",strjoin(string(excFrame),';'),"index",isequal(excFrame,[0 1 43 44]));
wrowc(fid,'warmup_frames',"2",string(nWarm),"frame",nWarm==2);
wrowc(fid,'aperture_outside_frames_any_method',"2",string(nFrameOut),"frame",nFrameOut==2);
wrowc(fid,'aperture_outside_frames_previous_observed',"-",string(nOutPrev),"frame",true);
wrowc(fid,'payload_bits_per_frame',"39872",string(o.payload_bits),"bit",double(o.payload_bits)==39872);
wrowc(fid,'payload_bits_per_method',"3827712",string(o.total_payload_bits),"bit",double(o.total_payload_bits)==3827712);
methods = ["fixed","previous","velocity"];
for m = 1:3
    wrowc(fid,"legacy_errors_"+methods(m),string(expVec(m)),string(actVec(m)),"bit",actVec(m)==expVec(m));
    wrowc(fid,"legacy_ber_"+methods(m),sprintf('%.17g',expVec(m)/double(o.total_payload_bits)),sprintf('%.17g',actVec(m)/double(o.total_payload_bits)),"bit/bit",actVec(m)==expVec(m));
end
wrowc(fid,'power_min_uW',sprintf('%.6f',pExp.min),sprintf('%.6f',min(pin)*1e6),"uW",abs(min(pin)*1e6-pExp.min)<5e-3);
wrowc(fid,'power_mean_uW',sprintf('%.6f',pExp.mean),sprintf('%.6f',mean(pin)*1e6),"uW",abs(mean(pin)*1e6-pExp.mean)<5e-3);
wrowc(fid,'power_max_uW',sprintf('%.6f',pExp.max),sprintf('%.6f',max(pin)*1e6),"uW",abs(max(pin)*1e6-pExp.max)<5e-3);
fclose(fid);
% ---- 1.4 八档噪声扫描（原随机流 s.seed） ----
levels = P.step1_regression.noise_levels_uA(:).';
ref = readtable(char(get_input(P,'legacy_sweep_csv').path),'Encoding','UTF-8');
assert(height(ref)==numel(levels),'参考 CSV 行数与协议噪声档数不符。');
scanRows = struct([]);
for i = 1:numel(levels)
    sigma = levels(i)*1e-6;
    cal = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',sigma, ...
        'source','step1_legacy_scan; R=0.30 A/W; eta=0.80');
    meta = struct('protocol_id',P.protocol_id, ...
        'case_id',sprintf('step1_legacy_scan_%05.2fuA',levels(i)),'case_group','step1_legacy_scan', ...
        'light_field','10m_archive_UWLD_20261125_195750','distance_m',10, ...
        'notes','第 1 步旧档八档噪声扫描（原 s.seed 随机流；复现原脚本与 CSV）');
    rows = rnv_measure_methods(s,"previous",3e-3,sigma,double(s.seed),cal,meta);
    if isempty(scanRows), scanRows = rows; else, scanRows(end+1) = rows; end %#ok<AGROW>
    fprintf('扫描 %.2f µA：硬判决 %d/%d；LDPC 后 %d/%d；失败码字 %d/%d\n', levels(i), ...
        rows.hard_errors_uncoded, rows.coded_bits, rows.ldpc_errors, rows.info_bits, ...
        rows.failed_codewords, rows.codewords);
end
T = struct2table(scanRows);
n = height(T);
T.ref_rms_uA = NaN(n,1); T.ref_ideal_uncoded_ber = NaN(n,1); T.ref_simulated_hard_ber = NaN(n,1);
T.ref_decoded_errors = NaN(n,1); T.ref_decoded_ber = NaN(n,1); T.ref_failed_codewords = NaN(n,1);
T.ref_information_bits = NaN(n,1); T.ref_codewords = NaN(n,1);
T.match_ideal_ber = false(n,1); T.match_hard_ber = false(n,1); T.match_decoded_errors = false(n,1);
T.match_decoded_ber = false(n,1); T.match_failed_codewords = false(n,1); T.match_denominators = false(n,1);
for i = 1:n
    [d,j] = min(abs(ref.rms_uA-T.noise_rms_uA(i)));
    assert(d<1e-9,'参考 CSV 缺少噪声档 %.4f µA。',T.noise_rms_uA(i));
    T.ref_rms_uA(i) = ref.rms_uA(j);
    T.ref_ideal_uncoded_ber(i) = ref.ideal_uncoded_ber(j);
    T.ref_simulated_hard_ber(i) = ref.simulated_hard_ber(j);
    T.ref_decoded_errors(i) = ref.decoded_errors(j);
    T.ref_decoded_ber(i) = ref.decoded_ber(j);
    T.ref_failed_codewords(i) = ref.failed_codewords(j);
    T.ref_information_bits(i) = ref.information_bits(j);
    T.ref_codewords(i) = ref.codewords(j);
    T.match_ideal_ber(i) = abs(T.ideal_ber_weighted(i)-ref.ideal_uncoded_ber(j)) <= 1e-12*max(abs(ref.ideal_uncoded_ber(j)),1e-18)+1e-18;
    T.match_hard_ber(i) = abs(T.ber_hard_uncoded(i)-ref.simulated_hard_ber(j)) <= 1e-15;
    T.match_decoded_errors(i) = T.ldpc_errors(i)==ref.decoded_errors(j);
    T.match_decoded_ber(i) = abs(T.ber_ldpc_info(i)-ref.decoded_ber(j)) <= 1e-15;
    T.match_failed_codewords(i) = T.failed_codewords(i)==ref.failed_codewords(j);
    T.match_denominators(i) = T.info_bits(i)==ref.information_bits(j) && T.codewords(i)==ref.codewords(j);
    fprintf('核对 %.2f µA：ideal %d；硬判决 BER %d；译码错误 %d；译码 BER %d；失败码字 %d；分母 %d\n', ...
        T.noise_rms_uA(i), T.match_ideal_ber(i), T.match_hard_ber(i), T.match_decoded_errors(i), ...
        T.match_decoded_ber(i), T.match_failed_codewords(i), T.match_denominators(i));
end
allMatch = all(T.match_ideal_ber & T.match_hard_ber & T.match_decoded_errors & T.match_decoded_ber & T.match_failed_codewords & T.match_denominators);
fprintf('第 1 步八档扫描复现：%s\n', char(ternary(allMatch,"全部一致","存在不一致")));
writetable(T,fullfile(fd,'legacy_noise_scan.csv'),'Encoding','UTF-8');
% ---- 会话缓存 ----
sc = s;
for fn = {'camera_e','camera_axis_m'}
    if isfield(sc,fn{1}), sc = rmfield(sc,fn{1}); end
end
archiveSha = local_sha256(matPath);
save(fullfile(root,'work','session_10m.mat'),'sc','archiveDir','archiveSha','-v7.3');
fprintf('会话缓存：work/session_10m.mat；归档 SHA256 %s\n', archiveSha);
fprintf('第 1 步完成 %s\n', datestr(now,'HH:MM:SS'));
end

function wrowc(fid,name,expStr,actStr,unit,pass)
fprintf(fid,'%s,"%s","%s",%s,%d\n',char(name),char(string(expStr)),char(string(actStr)),char(string(unit)),logical(pass));
end

% =====================================================================
function step2_10m(root,P)
fprintf('\n---- 第 2 步：10 m 主工况（5 接收种子 × 5 噪声档）与方法对照 ----\n');
cacheFile = fullfile(root,'work','session_10m.mat');
assert(isfile(cacheFile),'缺少 work/session_10m.mat；请先运行 run_receiver_noise_validation(''step1'')。');
S = load(cacheFile,'sc','archiveSha');
s = S.sc;
matPath = char(get_input(P,'archive_10m').path);
assert(strcmpi(local_sha256(matPath),string(S.archiveSha)),'归档 SHA256 与 step1 缓存不一致，请重跑 step1。');
C = P.step2_validation.case_10m_main;
seeds = double(C.receive_seeds(:).');
levels = double(C.noise_levels_uA(:).');
rows = struct([]);
for iSeed = 1:numel(seeds)
    receiveSeed = seeds(iSeed);
    for iLevel = 1:numel(levels)
        sigma = levels(iLevel)*1e-6;
        cal = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',sigma, ...
            'source','10m_main; R=0.30 A/W; eta=0.80; DVB-S2 LDPC 1/2');
        meta = struct('protocol_id',P.protocol_id, ...
            'case_id',sprintf('10m_main_prev3mm_seed%d_noise%.2fuA',receiveSeed,levels(iLevel)), ...
            'case_group','10m_main','light_field','10m_archive_UWLD_20261125_195750','distance_m',10, ...
            'notes','第 2 步 10 m 主工况：固定原 10 m 光场；3 mm 半径；上一帧保持');
        r = rnv_measure_methods(s,"previous",3e-3,sigma,receiveSeed,cal,meta);
        fprintf('10m_main seed=%d noise=%.2f µA：硬判决 %d/%d；LDPC 后 %d/%d；失败码字 %d/%d\n', receiveSeed, levels(iLevel), ...
            r.hard_errors_uncoded, r.coded_bits, r.ldpc_errors, r.info_bits, r.failed_codewords, r.codewords);
        if isempty(rows), rows = r; else, rows(end+1) = r; end %#ok<AGROW>
    end
end
M = P.step2_validation.method_comparison_optional;
methodSeeds = double(M.receive_seeds(:).');
methodLevels = double(M.noise_levels_uA(:).');
methodNames = string(M.methods);
for iSeed = 1:numel(methodSeeds)
    for iLevel = 1:numel(methodLevels)
        sigma = methodLevels(iLevel)*1e-6;
        cal = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',sigma, ...
            'source','10m_methods; R=0.30 A/W; eta=0.80; DVB-S2 LDPC 1/2');
        meta = struct('protocol_id',P.protocol_id, ...
            'case_id',sprintf('10m_methods_seed%d_noise%.2fuA',methodSeeds(iSeed),methodLevels(iLevel)), ...
            'case_group','10m_methods','light_field','10m_archive_UWLD_20261125_195750','distance_m',10, ...
            'notes','第 2 步方法对照：固定光轴/上一帧保持/匀速预测（同一功率数组）');
        rr = rnv_measure_methods(s,methodNames,3e-3,sigma,methodSeeds(iSeed),cal,meta);
        if isempty(rows), rows = rr; else, rows = [rows, rr]; end %#ok<AGROW>
        for k = 1:numel(rr)
            fprintf('10m_methods seed=%d noise=%.2f µA method=%s：硬判决 %d/%d；LDPC 后 %d/%d；失败码字 %d/%d\n', ...
                methodSeeds(iSeed), methodLevels(iLevel), rr(k).method, rr(k).hard_errors_uncoded, rr(k).coded_bits, ...
                rr(k).ldpc_errors, rr(k).info_bits, rr(k).failed_codewords, rr(k).codewords);
        end
    end
end
T = struct2table(rows);
writetable(T,fullfile(root,'结果','receiver_noise_by_seed.csv'),'Encoding','UTF-8');
fprintf('已写 receiver_noise_by_seed.csv：%d 行 × %d 列\n', height(T), width(T));
fprintf('第 2 步（10 m）完成 %s\n', datestr(now,'HH:MM:SS'));
end
% =====================================================================
function make_summary(root,P)
fprintf('\n---- 汇总与图 ----\n');
fd = fullfile(root,'结果');
cand = {fullfile(fd,'receiver_noise_by_seed.csv'), fullfile(root,'receiver_noise_5m_by_seed.csv'), fullfile(fd,'receiver_noise_5m_by_seed.csv')};
files = {};
for i = 1:numel(cand)
    if isfile(cand{i}), files{end+1} = cand{i}; end %#ok<AGROW>
end
files = unique(files);
T = table();
for i = 1:numel(files)
    if isfile(files{i})
        t = readtable(files{i},'TextType','string','Encoding','UTF-8');
        fprintf('读入 %s：%d 行\n', files{i}, height(t));
        if isempty(T), T = t; else, T = [T; t]; end %#ok<AGROW>
    else
        fprintf('未找到 %s（5 m 对照可能尚未完成）\n', files{i});
    end
end
assert(~isempty(T),'没有可汇总的逐种子结果（receiver_noise_by_seed.csv 缺失）。');
berUncodedPayload = NaN; uncodedBits = NaN;
legFile = fullfile(fd,'legacy_regression.csv');
if isfile(legFile)
    L = readtable(legFile,'TextType','string','Encoding','UTF-8');
    eSel = L.actual(L.check=="legacy_errors_previous");
    bSel = L.actual(L.check=="payload_bits_per_method");
    eVal = NaN; bVal = NaN;
    if isscalar(eSel)
        if isnumeric(eSel), eVal = double(eSel); else, eVal = str2double(eSel); end
    end
    if isscalar(bSel)
        if isnumeric(bSel), bVal = double(bSel); else, bVal = str2double(bSel); end
    end
    if isfinite(eVal) && isfinite(bVal) && bVal>0
        berUncodedPayload = eVal/bVal;
        uncodedBits = bVal;
        fprintf('旧档未编码回放（上一帧保持；2 µA）：BER = %.0f/%.0f = %.9g\n', eVal, bVal, berUncodedPayload);
    else
        warning('未能从 legacy_regression.csv 读取旧档未编码回放口径。');
    end
end
[g,~] = findgroups(T.case_group, T.method, round(T.noise_rms_uA,6));
out = struct([]);
for k = 1:max(g)
    sub = T(g==k,:);
    o = struct();
    o.case_group = sub.case_group(1);
    o.distance_m = sub.distance_m(1);
    o.method = sub.method(1);
    o.radius_mm = 1e3*sub.radius_m(1);
    o.noise_rms_uA = round(sub.noise_rms_uA(1),6);
    o.n_runs = height(sub);
    o.light_fields = strjoin(unique(sub.light_field),' | ');
    o.receive_seeds = strjoin(string(sort(sub.receive_seed)),';');
    fInc = unique(sub.frames_included);
    assert(isscalar(fInc),'同一组内共同有效帧数不一致。');
    o.frames_included_each = fInc;
    o.power_min_uW = min(sub.power_min_uW);
    o.power_mean_uW = mean(sub.power_mean_uW);
    o.power_max_uW = max(sub.power_max_uW);
    o.coded_bits_total = sum(sub.coded_bits);
    o.hard_errors_total = sum(sub.hard_errors_uncoded);
    o.ber_hard_coded = o.hard_errors_total/o.coded_bits_total;
    o.hard_ber_run_min = min(sub.ber_hard_uncoded);
    o.hard_ber_run_max = max(sub.ber_hard_uncoded);
    o.info_bits_total = sum(sub.info_bits);
    o.ldpc_errors_total = sum(sub.ldpc_errors);
    o.ber_ldpc_info = o.ldpc_errors_total/o.info_bits_total;
    o.ldpc_ber_run_min = min(sub.ber_ldpc_info);
    o.ldpc_ber_run_max = max(sub.ber_ldpc_info);
    o.codewords_total = sum(sub.codewords);
    o.failed_codewords_total = sum(sub.failed_codewords);
    o.failed_fraction = o.failed_codewords_total/o.codewords_total;
    o.failed_codewords_note = string(sprintf('%d/%d',o.failed_codewords_total,o.codewords_total));
    o.info_rate_bps = mean(sub.info_rate_bps);
    o.ideal_ber_weighted = mean(sub.ideal_ber_weighted);
    if o.ldpc_errors_total==0
        o.ldpc_zero_note = sprintf('0/%d，本批未观察到误码',o.info_bits_total);
    else
        o.ldpc_zero_note = "";
    end
    if o.hard_errors_total==0
        o.hard_zero_note = sprintf('0/%d，本批未观察到误码',o.coded_bits_total);
    else
        o.hard_zero_note = "";
    end
    o.ber_uncoded_payload = NaN;
    o.uncoded_payload_bits = NaN;
    if o.case_group=="10m_main" && abs(o.noise_rms_uA-2.00)<1e-6
        o.ber_uncoded_payload = berUncodedPayload;
        o.uncoded_payload_bits = uncodedBits;
    end
    if isempty(out), out = o; else, out(end+1) = o; end %#ok<AGROW>
end
S = struct2table(out);
S = sortrows(S,{'case_group','method','noise_rms_uA'},{'ascend','ascend','ascend'});
writetable(S,fullfile(fd,'receiver_noise_summary.csv'),'Encoding','UTF-8');
disp(S(:,{'case_group','method','radius_mm','noise_rms_uA','n_runs','frames_included_each', ...
    'hard_errors_total','ber_hard_coded','ldpc_errors_total','ber_ldpc_info','failed_codewords_note','ideal_ber_weighted'}));
make_figures(root,S,T);
fprintf('汇总完成：receiver_noise_summary.csv（%d 行）\n',height(S));
end

% =====================================================================
function make_figures(root,S,T)
figDir = fullfile(root,'图');
font = 'Microsoft YaHei';
% ---------- 图 1：10 m 主工况噪声敏感性 ----------
main = S(S.case_group=="10m_main",:);
if ~isempty(main)
    n = height(main);
    xpos = 1:n;
    xlab = compose('%.2f µA',main.noise_rms_uA);
    sub = T(T.case_group=="10m_main",:);
    fig = figure('Visible','off','Color','w','Position',[60 60 1240 900]);
    tl = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    ax1 = nexttile(tl); hold(ax1,'on'); box(ax1,'on'); grid(ax1,'on');
    jitter = linspace(-0.10,0.10,6);
    for i = 1:n
        rows = sub(abs(round(sub.noise_rms_uA,6)-round(main.noise_rms_uA(i),6))<1e-9,:);
        for k = 1:height(rows)
            semilogy(ax1,xpos(i)+jitter(k),rows.ber_hard_uncoded(k),'o','MarkerSize',3.5, ...
                'Color',[.72 .72 .72],'HandleVisibility','off');
        end
    end
    yH = main.ber_hard_coded; yL = main.ber_ldpc_info;
    semilogy(ax1,xpos,yH,'o-','Color',[0 .35 .75],'LineWidth',1.6,'MarkerSize',7,'MarkerFaceColor','w', ...
        'DisplayName','译码前硬判决 BER（编码比特分母）');
    yLp = yL; yLp(yLp<=0) = NaN;
    semilogy(ax1,xpos,yLp,'s-','Color',[.85 .2 .15],'LineWidth',1.6,'MarkerSize',7,'MarkerFaceColor','w', ...
        'DisplayName','LDPC 译码后 BER（信息比特分母）');
    semilogy(ax1,xpos,main.ideal_ber_weighted,'k--','LineWidth',1.1,'DisplayName','逐帧理论 BER 加权（解析）');
    for i = 1:n
        if yL(i)<=0
            semilogy(ax1,xpos(i),1.2e-9,'s','MarkerSize',7,'MarkerFaceColor','w','Color',[.85 .2 .15],'HandleVisibility','off');
            text(ax1,xpos(i),2.5e-11,sprintf('0/%s',addcommas(main.info_bits_total(i))), ...
                'FontSize',8,'HorizontalAlignment','center','Color',[.7 .15 .1]);
        end
        if yH(i)<=0
            semilogy(ax1,xpos(i),1.2e-9,'o','MarkerSize',7,'MarkerFaceColor','w','Color',[0 .35 .75],'HandleVisibility','off');
            text(ax1,xpos(i),6e-11,sprintf('0/%s',addcommas(main.coded_bits_total(i))), ...
                'FontSize',8,'HorizontalAlignment','center','Color',[.15 .3 .65]);
        end
    end
    set(ax1,'YScale','log','YLim',[1e-11 1],'XTick',xpos,'XTickLabel',xlab);
    xlabel(ax1,'判决噪声档（µA RMS）'); ylabel(ax1,'BER');
    title(ax1,'10 m 旧档光场 · 3 mm 半径 · 上一帧保持（5 个接收种子汇总；灰点为单种子硬判决）');
    legend(ax1,'Location','eastoutside');
    ax2 = nexttile(tl); hold(ax2,'on'); box(ax2,'on'); grid(ax2,'on');
    bar(ax2,xpos,main.failed_fraction,.6,'FaceColor',[.35 .6 .85]);
    for i = 1:n
        text(ax2,xpos(i),main.failed_fraction(i),char(main.failed_codewords_note(i)), ...
            'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',9);
    end
    set(ax2,'XTick',xpos,'XTickLabel',xlab);
    ylim(ax2,[0 1.05]);
    xlabel(ax2,'判决噪声档（µA RMS）'); ylabel(ax2,'失败码字比例');
    title(ax2,'LDPC 失败码字数 / 总码字数（柱上为 k/n；每组 5 个接收种子共 295 个码字）');
    set(findall(fig,'-property','FontName'),'FontName',font);
    exportgraphics(fig,fullfile(figDir,'10m噪声敏感性_BER与码字失败.png'),'Resolution',160);
    close(fig);
end
% ---------- 图 2：旧档八档噪声扫描复现 ----------
legFile = fullfile(root,'结果','legacy_noise_scan.csv');
if isfile(legFile)
    L = readtable(legFile,'TextType','string','Encoding','UTF-8');
    n = height(L);
    xpos = 1:n;
    xlab = compose('%.2f',L.noise_rms_uA);
    fig = figure('Visible','off','Color','w','Position',[60 60 1240 900]);
    tl = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    ax1 = nexttile(tl); hold(ax1,'on'); box(ax1,'on'); grid(ax1,'on');
    yH = L.ber_hard_uncoded; yHp = yH; yHp(yHp<=0) = NaN;
    semilogy(ax1,xpos,yHp,'o-','LineWidth',1.5,'MarkerSize',6,'DisplayName','本轮复现（硬判决）');
    yR = L.ref_simulated_hard_ber; yRp = yR; yRp(yRp<=0) = NaN;
    semilogy(ax1,xpos,yRp,'x--','LineWidth',1.2,'MarkerSize',8,'DisplayName','原 10m接收噪声扫描.csv');
    for i = 1:n
        if yH(i)<=0
            text(ax1,xpos(i),1.3e-6,sprintf('0/%s',addcommas(L.coded_bits(i))), ...
                'FontSize',7.5,'HorizontalAlignment','center','Color',[0 .35 .75]);
        end
    end
    set(ax1,'YScale','log','YLim',[1e-7 1],'XTick',xpos,'XTickLabel',xlab,'XLim',[0.5 n+0.5]);
    xlabel(ax1,'判决噪声 RMS（µA）'); ylabel(ax1,'译码前硬判决 BER（编码比特分母）');
    title(ax1,'旧档 3 mm 上一帧保持 · 八档噪声扫描：硬判决 BER 复现（0 处标注 0/N）');
    legend(ax1,'Location','southeast');
    ax2 = nexttile(tl); hold(ax2,'on'); box(ax2,'on'); grid(ax2,'on');
    yL = L.ber_ldpc_info; yLp = yL; yLp(yLp<=0) = NaN;
    yQ = L.ref_decoded_ber; yQp = yQ; yQp(yQp<=0) = NaN;
    semilogy(ax2,xpos,yLp,'s-','LineWidth',1.5,'MarkerSize',6,'DisplayName','本轮复现（LDPC 1/2 译码后）');
    semilogy(ax2,xpos,yQp,'d--','LineWidth',1.2,'MarkerSize',8,'DisplayName','原 10m接收噪声扫描.csv');
    for i = 1:n
        if yL(i)<=0
            text(ax2,xpos(i),2.5e-7,sprintf('0/%s',addcommas(L.info_bits(i))), ...
                'FontSize',7.5,'HorizontalAlignment','center','Color',[.85 .2 .15]);
        end
    end
    set(ax2,'YScale','log','YLim',[1e-7 1],'XTick',xpos,'XTickLabel',xlab,'XLim',[0.5 n+0.5]);
    xlabel(ax2,'判决噪声 RMS（µA）'); ylabel(ax2,'LDPC 译码后 BER（信息比特分母）');
    title(ax2,'旧档八档扫描：LDPC 译码后 BER 复现（前 4 档为 0 误码，标注 0/N）');
    legend(ax2,'Location','southeast');
    title(tl,'整数项（误码数、失败码字、码字数、信息比特数）逐项一致：59 个码字 / 1,911,600 信息比特');
    set(findall(fig,'-property','FontName'),'FontName',font);
    exportgraphics(fig,fullfile(figDir,'旧档八档噪声扫描复现.png'),'Resolution',160);
    close(fig);
end
% ---------- 图 3：5 m 与 10 m 对照 ----------
five = S(S.case_group=="5m_control",:);
if ~isempty(five)
    levels = unique(round(five.noise_rms_uA,6));
    ten = S(S.case_group=="10m_main",:);
    ten = ten(ismember(round(ten.noise_rms_uA,6),levels),:);
    fig = figure('Visible','off','Color','w','Position',[60 60 1160 820]);
    tl = tiledlayout(fig,2,1,'TileSpacing','compact','Padding','compact');
    ax1 = nexttile(tl); hold(ax1,'on'); box(ax1,'on'); grid(ax1,'on');
    X = 1:numel(levels);
    Y = [five.ber_hard_coded, ten.ber_hard_coded];
    b = bar(ax1,X,Y,.75);
    b(1).FaceColor = [.85 .5 .2]; b(2).FaceColor = [0 .35 .75];
    for i = 1:numel(levels)
        for j = 1:2
            if Y(i,j)==0
                txt = sprintf('0/%s',addcommas(choose(j,five.coded_bits_total(i),ten.coded_bits_total(i))));
            else
                txt = sprintf('%.3g',Y(i,j));
            end
            text(ax1,X(i)+choose(j,-0.19,0.19),max(Y(i,j),0.006),txt, ...
                'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',8);
        end
    end
    set(ax1,'XTick',X,'XTickLabel',compose('%.2f µA',levels));
    ylabel(ax1,'译码前硬判决 BER（编码比特分母）'); xlabel(ax1,'判决噪声档');
    legend(ax1,{'5 m · 6F L6（3 个波动种子汇总）','10 m 旧档（5 个接收种子汇总）'},'Location','northwest');
    title(ax1,'硬判决 BER：5 m 对照 vs 10 m 主工况（3 mm、上一帧保持）');
    ax2 = nexttile(tl); hold(ax2,'on'); box(ax2,'on'); grid(ax2,'on');
    Y2 = [five.ber_ldpc_info, ten.ber_ldpc_info];
    b2 = bar(ax2,X,Y2,.75);
    b2(1).FaceColor = [.85 .5 .2]; b2(2).FaceColor = [0 .35 .75];
    for i = 1:numel(levels)
        for j = 1:2
            if j==1
                k = five.ldpc_errors_total(i); nn = five.info_bits_total(i);
            else
                k = ten.ldpc_errors_total(i); nn = ten.info_bits_total(i);
            end
            if k==0
                txt = sprintf('0/%s',addcommas(nn));
            else
                txt = sprintf('%s/%s',addcommas(k),addcommas(nn));
            end
            text(ax2,X(i)+choose(j,-0.19,0.19),max(Y2(i,j),0.006),txt, ...
                'HorizontalAlignment','center','VerticalAlignment','bottom','FontSize',8);
        end
    end
    set(ax2,'XTick',X,'XTickLabel',compose('%.2f µA',levels));
    ylabel(ax2,'LDPC 译码后 BER（信息比特分母）'); xlabel(ax2,'判决噪声档');
    title(ax2,sprintf('柱上为信息错误数/信息比特；失败码字：5 m %s；10 m %s', ...
        strjoin(compose('%d/%d',five.failed_codewords_total,five.codewords_total),'、'), ...
        strjoin(compose('%d/%d',ten.failed_codewords_total,ten.codewords_total),'、')));
    set(findall(fig,'-property','FontName'),'FontName',font);
    exportgraphics(fig,fullfile(figDir,'5m与10m对照.png'),'Resolution',160);
    close(fig);
end
% ---------- 图 4：接收方法对照 ----------
mth = S(S.case_group=="10m_methods",:);
if ~isempty(mth)
    methods = ["fixed","previous","velocity"];
    levels = unique(round(mth.noise_rms_uA,6));
    fig = figure('Visible','off','Color','w','Position',[60 60 1120 760]);
    ax = axes(fig); hold(ax,'on'); box(ax,'on'); grid(ax,'on');
    Y = NaN(numel(levels),numel(methods));
    for i = 1:numel(levels)
        for m = 1:numel(methods)
            row = mth(abs(mth.noise_rms_uA-levels(i))<1e-6 & mth.method==methods(m),:);
            if height(row)==1, Y(i,m) = row.ber_ldpc_info; end
        end
    end
    b = bar(ax,1:numel(levels),Y,.72);
    b(1).FaceColor = [.45 .45 .45]; b(2).FaceColor = [0 .35 .75]; b(3).FaceColor = [.85 .5 .2];
    for i = 1:numel(levels)
        for m = 1:numel(methods)
            row = mth(abs(mth.noise_rms_uA-levels(i))<1e-6 & mth.method==methods(m),:);
            if height(row)==1
                txt = sprintf('%d/%d',row.failed_codewords_total,row.codewords_total);
                text(ax,i-0.24+(m-1)*0.24,max(Y(i,m),0.0015),txt,'FontSize',8, ...
                    'HorizontalAlignment','center','VerticalAlignment','bottom');
            end
        end
    end
    set(ax,'XTick',1:numel(levels),'XTickLabel',compose('%.2f µA',levels));
    ylabel(ax,'LDPC 译码后 BER（信息比特分母）'); xlabel(ax,'判决噪声档');
    legend(ax,{'固定光轴','上一帧保持','匀速预测'},'Location','northwest');
    title(ax,'接收方法对照（10 m 旧档，3 mm，3 个接收种子；柱上为失败码字 k/n，每方法 177 码字）');
    set(findall(fig,'-property','FontName'),'FontName',font);
    exportgraphics(fig,fullfile(figDir,'接收方法对照.png'),'Resolution',160);
    close(fig);
end
end

function v = choose(cond,a,b)
if cond==1, v = a; else, v = b; end
end

function t = title_main(main)
t = sprintf('10 m 旧档光场 · 3 mm 半径 · 上一帧保持（5 个接收种子汇总；方案参考档 0.10 µA）');
end

function s = addcommas(n)
s = sprintf('%d', round(n));
s = regexprep(s,'(\d)(?=(\d{3})+$)','$1,');
end