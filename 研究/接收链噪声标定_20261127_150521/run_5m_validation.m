function run_5m_validation(mode)
%RUN_5M_VALIDATION 第 2 步 5 m 对照：6F L6 三个波动种子 × 三个噪声档的接收链回放。
%
% 用法（在本轮目录 E:/UWLD/研究/接收链噪声标定_20261127_150521 下）：
%   matlab -batch "addpath('E:/UWLD','-begin'); addpath(fullfile(pwd,'work')); run_5m_validation"
%   matlab -batch "addpath('E:/UWLD','-begin'); addpath(fullfile(pwd,'work')); run_5m_validation('smoke')"
% 第二条只跑一个会话、一个噪声档，用于确认流程与输出列（不写最终 CSV/notes）。
%
% 产出（仅写本轮目录）：
%   work/session_5m_<wave_seed>.mat   会话缓存 sc（去 camera_e/camera_axis_m，-v7.3）
%   receiver_noise_5m_by_seed.csv     9 行 = 3 波动种子 × 3 噪声档，列序 = rnv_measure_methods 字段序
%   日志/5m_validation.log            运行日志（含 DONE 标记与逐行计时）
%
% 固定口径（protocol.json / 工作方案第 2 步）：6F L6 归档、5 m、3 mm 半径、
% 上一帧保持、噪声档 0.10/0.40/2.00 µA、receive_seed = wave_seed + 1、
% cal: R=0.30 A/W, eta=0.80。本脚本只读 E:/UWLD 生产代码与 6F 归档，不修改它们。
arguments
    mode (1,1) string {mustBeMember(mode,["full","smoke"])} = "full"
end

root = fileparts(mfilename('fullpath'));
if isempty(root), root = pwd; end
addpath('E:/UWLD','-begin');
addpath(fullfile(root,'work'));

protocolId = "rnv-20261127-150521";
archive6F = "E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j";
waveSeeds = [638000 638001 638002];
noiseLevels_uA = [0.10 0.40 2.00];
radius_m = 3e-3;
method = "previous";
runFull = mode == "full";
if ~runFull
    waveSeeds = 638000;
    noiseLevels_uA = 0.10;
end
expectedRows = numel(waveSeeds)*numel(noiseLevels_uA);

workDir = fullfile(root,'work');
logDir = fullfile(root,'日志');
outDir = fullfile(root,'结果');
for d = {workDir, logDir, outDir}
    if ~isfolder(d{1}), mkdir(d{1}); end
end
logFile = fullfile(logDir,'5m_validation.log');
csvFile = fullfile(root,'receiver_noise_5m_by_seed.csv');

if runFull
    if isfile(logFile), delete(logFile); end
    diary(logFile);
    diaryGuard = onCleanup(@() diary('off')); %#ok<NASGU> % 保证异常退出前日志刷盘
end

fprintf('==== 第 2 步 5 m 对照开始（mode=%s）%s ====\n', mode, stamp());
fprintf('本轮目录：%s\n', root);
fprintf('6F 归档：%s\n', archive6F);
fprintf('波动种子：%s；噪声档：%s µA；接收方法：%s；孔径半径：%.4g m\n', ...
    mat2str(waveSeeds), mat2str(noiseLevels_uA), method, radius_m);

try
    cfg = jsondecode(fileread(fullfile(archive6F,'config_input.json')));
    fprintf(['5 m 物理输入（config_input.json）：distance=%.1f m waist=%.4g m window=%.4g m ', ...
        'frames=%d dt=%.3f s input=%.3g W levels=%s wave_seeds=%s\n'], ...
        cfg.distance_m, cfg.waist_radius_m, cfg.window_m, cfg.frames, cfg.dt_s, ...
        cfg.input_power_w, mat2str(cfg.levels(:).'), mat2str(cfg.wave_seeds(:).'));

    tAll = tic;
    rowsCell = cell(0,1);
    for ws = waveSeeds
        fprintf('\n[%s] 创建 5 m 接收会话：uwld_receiver_session(6,%d,"medium")\n', stamp(), ws);
        t0 = tic;
        s = uwld_receiver_session(6, ws, "medium");
        tSession = toc(t0);
        fprintf('  会话完成（%.1f s）：level=%d seed=%d dose=%s 帧数=%d included=%d/%d\n', ...
            tSession, s.level, s.seed, s.dose, numel(s.frame0), nnz(s.included), numel(s.frame0));
        fprintf('  radii_m=%s methods=%s fps=%g input_w=%.3g distance_m=%.3g\n', ...
            mat2str(s.radii_m(:).'), strjoin(cellstr(string(s.methods(:)).'),','), ...
            s.fps, s.input_w, s.distance_m);
        fprintf('  共同有效帧（0 起算）：%s\n', mat2str(find(s.included).'-1));
        sel = s.rows(string(s.rows.method)==method & abs(s.rows.radius_m-radius_m)<1e-12, :);
        assert(height(sel)==numel(s.frame0), '逐帧记录行数与帧数不一致。');
        reasons = string(sel.method_exclusion_reason);
        [reasonNames,~,reasonIdx] = unique(reasons);
        reasonCounts = accumarray(reasonIdx,1);
        fprintf('  %s@%.4g m 排除帧（0 起算）：%s\n', method, radius_m, ...
            mat2str(find(~sel.included_method).'-1'));
        fprintf('  %s@%.4g m 排除原因：%s\n', method, radius_m, ...
            strjoin(cellstr(reasonNames+"×"+string(reasonCounts)), '；'));

        sc = s;
        if isfield(sc,'camera_e'), sc = rmfield(sc,'camera_e'); end
        if isfield(sc,'camera_axis_m'), sc = rmfield(sc,'camera_axis_m'); end
        cacheFile = fullfile(workDir, sprintf('session_5m_%d.mat', ws));
        save(cacheFile,'sc','-v7.3');
        finfo = dir(cacheFile);
        fprintf('  会话缓存：%s（%.1f MB）\n', cacheFile, finfo.bytes/1e6);

        receiveSeed = ws + 1;
        for nu = noiseLevels_uA
            sigma = nu*1e-6;
            cal = struct('responsivity_a_w',0.30,'coupling',0.80, ...
                'decision_noise_rms_a',sigma,'source','5m_control; R=0.30 A/W; eta=0.80');
            meta = struct( ...
                'protocol_id',protocolId, ...
                'case_group','5m_control', ...
                'case_id',sprintf('5m_L6_seed%d_noise%.2fuA',ws,nu), ...
                'light_field',sprintf('5m_6F_L6_seed%d',ws), ...
                'distance_m',5, ...
                'notes','5m 对照：6F 归档光场，3 mm，上一帧保持');
            fprintf('  [%s] 测量 %s：noise=%.2f µA sigma=%.3e A receive_seed=%d bit_noise_seed=%d\n', ...
                stamp(), meta.case_id, nu, sigma, receiveSeed, 817001+receiveSeed);
            t1 = tic;
            r = rnv_measure_methods(s, method, radius_m, sigma, receiveSeed, cal, meta);
            tCase = toc(t1);
            rowsCell{end+1,1} = r(:); %#ok<AGROW>
            fprintf(['    完成（%.1f s）：frames=%d power=%.6f/%.6f/%.6f µW；', ...
                'hard=%d/%d ber=%.12g；LDPC=%d/%d ber=%.12g；fail=%d/%d；', ...
                'ideal=%.12g；info_rate=%.1f bps\n'], ...
                tCase, r.frames_included, r.power_min_uW, r.power_mean_uW, r.power_max_uW, ...
                r.hard_errors_uncoded, r.coded_bits, r.ber_hard_uncoded, ...
                r.ldpc_errors, r.info_bits, r.ber_ldpc_info, ...
                r.failed_codewords, r.codewords, r.ideal_ber_weighted, r.info_rate_bps);
        end
    end
    rowsAll = vertcat(rowsCell{:});
    totalSec = toc(tAll);
    fprintf('\n[%s] 全部测量完成：%d 行，总耗时 %.1f s（会话创建 + 测量）。\n', ...
        stamp(), numel(rowsAll), totalSec);
    assert(numel(rowsAll)==expectedRows, '行数不符：%d / %d。', numel(rowsAll), expectedRows);
catch err
    fprintf(2,'FAIL %s\n%s\n', stamp(), getReport(err,'basic','hyperlinks','off'));
    if runFull, diary off; end
    rethrow(err);
end

if runFull
    T = struct2table(rowsAll);
    writetable(T, csvFile, 'Encoding','UTF-8');
    fprintf('CSV 已写：%s（%d 行 × %d 列，UTF-8，字段顺序 = rnv_measure_methods 输出）\n', ...
        csvFile, height(T), width(T));

    % ---- 自检：从 CSV 独立读回并复算关键分母与 BER ----
    V = readtable(csvFile, 'Encoding','UTF-8');
    assert(height(V)==expectedRows, 'CSV 行数不符：%d / %d。', height(V), expectedRows);
    assert(width(V)==width(T), 'CSV 列数不符：%d / %d。', width(V), width(T));
    assert(isequal(string(V.case_id), string(T.case_id)), 'CSV 行顺序与 case_id 不一致。');
    assert(all(V.distance_m==5), 'CSV distance_m 应为 5 m。');
    assert(all(abs(V.radius_m-radius_m)<1e-15), 'CSV radius_m 应为 3 mm。');
    assert(all(string(V.method)=="previous"), 'CSV method 应全为 previous。');
    assert(all(string(V.case_group)=="5m_control"), 'CSV case_group 应全为 5m_control。');
    assert(all(V.receive_seed==V.wave_seed+1), 'CSV receive_seed 应等于 wave_seed+1。');
    assert(all(V.ldpc_n==64800 & V.ldpc_k==32400), 'CSV LDPC 参数应为 DVB-S2 64800/32400。');
    assert(all(V.codewords==floor(V.frames_included.*V.payload_bits_per_frame./V.ldpc_n)), ...
        'CSV codewords 与 frames_included×payload_bits_per_frame/n 不一致。');
    assert(all(V.coded_bits==V.codewords.*V.ldpc_n) && all(V.info_bits==V.codewords.*V.ldpc_k), ...
        'CSV coded_bits/info_bits 与码字数不一致。');
    assert(all(V.failed_codewords<=V.codewords) && all(V.ldpc_errors>=0) && all(V.hard_errors_uncoded>=0), ...
        'CSV 计数越界。');
    assert(all(V.hard_errors_uncoded<=V.coded_bits) && all(V.ldpc_errors<=V.info_bits), ...
        'CSV 错误数超过分母。');
    relClose = @(a,b) all(abs(a-b) <= 1e-12*abs(b) + 1e-18);
    assert(relClose(V.ber_hard_uncoded, V.hard_errors_uncoded./V.coded_bits), ...
        'CSV 译码前硬判决 BER 复算不一致。');
    assert(relClose(V.ber_ldpc_info, V.ldpc_errors./V.info_bits), ...
        'CSV LDPC 译码后 BER 复算不一致。');
    assert(relClose(V.failed_fraction, V.failed_codewords./V.codewords), ...
        'CSV 失败码字比例复算不一致。');
    assert(max(abs(V.info_rate_bps - V.info_bits./(V.frames_included./V.fps))) < 1e-6, ...
        'CSV 有效信息速率复算不一致。');
    for ws = waveSeeds
        seedRows = V.wave_seed==ws;
        assert(nnz(seedRows)==numel(noiseLevels_uA), '种子 %d 的噪声档行数不符。', ws);
        assert(numel(unique(V.frames_included(seedRows)))==1, ...
            '种子 %d 各噪声档共同有效帧数应一致（同一会话）。', ws);
        assert(numel(unique(string(V.light_field(seedRows))))==1, ...
            '种子 %d 的 light_field 应一致。', ws);
        fprintf('  自检通过：wave_seed=%d，frames_included=%d，噪声档 %s µA 行齐全。\n', ...
            ws, V.frames_included(find(seedRows,1)), mat2str(sort(V.noise_rms_uA(seedRows).')));
    end
    fprintf('CSV 自检通过（行数、分母、BER、速率与码字数均可独立复算）。\n');

    disp(T(:,{'case_id','noise_rms_uA','receive_seed','frames_included', ...
        'power_min_uW','power_mean_uW','power_max_uW','hard_errors_uncoded','coded_bits', ...
        'ber_hard_uncoded','ldpc_errors','info_bits','ber_ldpc_info', ...
        'failed_codewords','codewords','ideal_ber_weighted'}));
    disp(T(:,{'case_id','failed_fraction','info_rate_bps','threshold_uW','notes'}));

    fprintf('\nDONE %s：5 m 对照 9 行测量、CSV 自检、3 个会话缓存与日志完成（总耗时 %.1f s）。\n', ...
        stamp(), totalSec);
    diary off;
else
    r = rowsAll(1);
    fprintf(['\nSMOKE 行摘要：case=%s frames=%d power=%.6f/%.6f/%.6f µW hard=%d/%d ' ...
        'ldpc=%d/%d fail=%d/%d ideal=%.12g\n'], ...
        r.case_id, r.frames_included, r.power_min_uW, r.power_mean_uW, r.power_max_uW, ...
        r.hard_errors_uncoded, r.coded_bits, r.ldpc_errors, r.info_bits, ...
        r.failed_codewords, r.codewords, r.ideal_ber_weighted);
    assert(r.frames_included>0 && r.codewords>=1, 'smoke 行无效。');
    fprintf('SMOKE_OK %s（未写最终 CSV/notes；会话缓存已写，可复用于全量运行）\n', stamp());
end
end

function s = stamp()
s = char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'));
end
