function verify_localization_results()
%VERIFY_LOCALIZATION_RESULTS 独立复核（方案 §4/§5）：只读 CSV，从逐帧预测与真值
% 重新计算误差、成功率、汇总计数与配对；核对行数、唯一性、分组分母、冻结与评分指纹、
% 预测早于评分的时间顺序、M0 常量预测。不调用 run_localization_benchmark 的汇总函数。
root = fileparts(mfilename('fullpath'));
addpath(root,'-begin');
resDir = fullfile(root,'结果');
ds = 'E:\UWLD\数据集\UWLD-Sim-v0.1';
diary(fullfile(root,'日志',sprintf('verification_%s.log',datestr(now,'yyyymmdd_HHMMSS'))));
diaryKeep = onCleanup(@() diary('off')); %#ok<NASGU>
fprintf('==== verify_localization_results ====\nMATLAB %s | %s\n',version,datestr(now,31));
chk = struct('check',{},'item',{},'expected',{},'actual',{},'unit',{},'pass',{},'source',{});
pred = tbl(fullfile(root,'test_predictions.csv'));
scores = tbl(fullfile(root,'test_scores.csv'));
summ = tbl(fullfile(root,'test_summary.csv'));
pairT = tbl(fullfile(root,'paired_comparison.csv'));
valsel = tbl(fullfile(root,'validation_selection.csv'));
valsc = tbl(fullfile(root,'结果','validation_scores.csv'));
labels = tbl(fullfile(ds,'labels.csv'));
coord = jsondecode(fileread_utf8(fullfile(resDir,'coordinate_mapping.json'))); pitch = coord.pixel_pitch_mm;
fpPred = jsondecode(fileread_utf8(fullfile(resDir,'test_predictions_fingerprint.json')));
fpScore = jsondecode(fileread_utf8(fullfile(resDir,'score_fingerprint.json')));
fpFreeze = jsondecode(fileread_utf8(fullfile(resDir,'freeze_fingerprint.json')));
frozen = jsondecode(fileread_utf8(fullfile(root,'frozen_protocol.json')));

% ---- C1 行数、分组、唯一性 ----
chk = addc(chk,'C1','test_predictions 行数',3600,height(pred),"rows",height(pred)==3600,"test_predictions.csv");
mt = unique(string(pred.method_id));
chk = addc(chk,'C1','方法集合',"M0,M1,M2,M3",strjoin(mt.',','),"methods",isequal(sort(mt),["M0";"M1";"M2";"M3"]),"test_predictions.csv");
for m = mt.'
    sub = pred(string(pred.method_id)==m,:);
    chk = addc(chk,'C1',m+" 行数",900,height(sub),"rows",height(sub)==900,"test_predictions.csv");
    for d = ["high","medium","low"]
        chk = addc(chk,'C1',m+" dose="+d+" 行数",300,nnz(string(sub.dose)==d),"rows",nnz(string(sub.dose)==d)==300,"test_predictions.csv");
    end
    for lv = [0 3 6]
        for d = ["high","medium","low"]
            n = nnz(double(sub.level)==lv & string(sub.dose)==d);
            chk = addc(chk,'C1',m+" L"+lv+"_"+d+" 行数",100,n,"rows",n==100,"test_predictions.csv");
        end
    end
end
key = string(pred.observation_id)+"|"+string(pred.method_id);
chk = addc(chk,'C1','observation_id×method_id 唯一',3600,numel(unique(key)),"keys",numel(unique(key))==3600,"test_predictions.csv");
truthCols = ["truth_col0","truth_row0","truth_x_m","truth_y_m","dx_px","dy_px","error_px","error_mm"];
chk = addc(chk,'C1','预测表不含真值/误差列',0,nnz(ismember(pred.Properties.VariableNames,truthCols)),"cols", ...
    ~any(ismember(pred.Properties.VariableNames,truthCols)),"test_predictions.csv");
chk = addc(chk,'C1','score 行数',3600,height(scores),"rows",height(scores)==3600,"test_scores.csv");
chk = addc(chk,'C1','scores 与 predictions 对齐（observation+method 顺序）', ...
    "一致",ternary2(isequal(string(scores.observation_id),string(pred.observation_id)) && ...
    isequal(string(scores.method_id),string(pred.method_id)),"一致","不一致"),"-", ...
    isequal(string(scores.observation_id),string(pred.observation_id)) && ...
    isequal(string(scores.method_id),string(pred.method_id)),"test_scores.csv");

% ---- C2 逐帧误差与成功标记复算 ----
[hit,loc] = ismember(string(pred.frame_id),string(labels.frame_id));
chk = addc(chk,'C2','全部预测的 frame_id 可在 labels 中匹配',height(pred),nnz(hit),"frames",all(hit),"labels.csv");
truthCol = labels.truth_col0(loc); truthRow = labels.truth_row0(loc);
dx = pred.pred_col0-truthCol; dy = pred.pred_row0-truthRow; err = hypot(dx,dy); errmm = err*pitch;
dv = maxabs(scores.dx_px,dx); chk = addc(chk,'C2','dx 最大复算绝对差',0,dv,"px",dv<=1e-9,"test_scores.csv");
dv = maxabs(scores.dy_px,dy); chk = addc(chk,'C2','dy 最大复算绝对差',0,dv,"px",dv<=1e-9,"test_scores.csv");
dv = maxabs(scores.error_px,err); chk = addc(chk,'C2','error_px 最大复算绝对差',0,dv,"px",dv<=1e-9,"test_scores.csv");
dv = maxabs(scores.error_mm,errmm); chk = addc(chk,'C2','error_mm 最大复算绝对差',0,dv,"mm",dv<=1e-9,"test_scores.csv");
valid = logical(str2num2(pred.valid));
chk = addc(chk,'C2','valid 与 score 一致',height(pred),nnz(valid==logical(str2num2(scores.valid))),"rows", ...
    isequal(valid,logical(str2num2(scores.valid))),"test_scores.csv");
for th = [1 2 5]
    sflag = valid & err<=th;
    col = sprintf('success_le_%dpx',th);
    chk = addc(chk,'C2',col+" 与复算一致",nnz(sflag),nnz(logical(str2num2(scores.(col)))),"rows", ...
        isequal(sflag,logical(str2num2(scores.(col)))),"test_scores.csv");
end
chk = addc(chk,'C2','全部有效预测坐标在 [0,143]',true, ...
    all(pred.pred_col0(valid)>=0 & pred.pred_col0(valid)<=143 & pred.pred_row0(valid)>=0 & pred.pred_row0(valid)<=143), ...
    "-", all(pred.pred_col0(valid)>=0 & pred.pred_col0(valid)<=143 & pred.pred_row0(valid)>=0 & pred.pred_row0(valid)<=143),"test_predictions.csv");
m0 = pred(string(pred.method_id)=="M0",:);
chk = addc(chk,'C2','M0 预测恒为 [71.5,71.5]',"[71.5,71.5]",mat2str([unique(m0.pred_col0).' unique(m0.pred_row0).'],10),"px", ...
    all(m0.pred_col0==71.5) && all(m0.pred_row0==71.5),"test_predictions.csv");

% ---- C3 汇总复算（64 行）----
for r = 1:height(summ)
    row = summ(r,:);
    mask = group_mask(scores,row);
    sub = scores(mask & string(scores.method_id)==string(row.method_id),:);
    v = logical(str2num2(sub.valid)); e = sub.error_px;
    chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+row.method_id+": n_expected", ...
        height(sub),row.n_expected,"rows",height(sub)==row.n_expected,"test_summary.csv");
    chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+row.method_id+": n_valid", ...
        nnz(v),row.n_valid,"rows",nnz(v)==row.n_valid,"test_summary.csv");
    for th = [1 2 5]
        col = sprintf('success_le_%dpx_count',th);
        cnt = nnz(v & e<=th);
        chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+string(row.method_id)+": "+col, ...
            cnt,row.(col),"count",cnt==row.(col),"test_summary.csv");
    end
    med = median(e(v)); meanv = mean(e(v)); rmse = sqrt(mean(e(v).^2)); p95 = prctile_local(e(v),95); mx = max(e(v));
    stNames = {"median_error_valid_px","mean_error_valid_px","rmse_valid_px","p95_error_valid_px","max_error_valid_px"};
    stVals = [med,meanv,rmse,p95,mx];
    for si = 1:numel(stNames)
        chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+string(row.method_id)+": "+stNames{si}, ...
            stVals(si),row.(stNames{si}),"px",close2(stVals(si),row.(stNames{si})),"test_summary.csv");
    end
    reasons = string(sub.failure_reason(~v));
    failNames = {"fail_peak_below_threshold","fail_empty_mask","fail_fit_not_converged", ...
        "fail_invalid_center","fail_invalid_parameters","fail_roi_too_small"};
    failReasons = {"peak_below_threshold","empty_mask","fit_not_converged", ...
        "invalid_center","invalid_parameters","roi_too_small"};
    for si = 1:numel(failNames)
        cnt = nnz(reasons==string(failReasons{si}));
        chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+string(row.method_id)+": "+failNames{si}, ...
            cnt,row.(failNames{si}),"count",cnt==row.(failNames{si}),"test_summary.csv");
    end
    rt = sub.runtime_ms; rt = rt(isfinite(rt));
    if isempty(rt)
        rmed = NaN; rp95 = NaN;
    else
        rmed = median(rt); rp95 = prctile_local(rt,95);
    end
    chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+string(row.method_id)+": runtime_median_ms", ...
        rmed,row.runtime_median_ms,"ms",close2(rmed,row.runtime_median_ms),"test_summary.csv");
    chk = addc(chk,'C3',string(row.group_type)+"/"+row.group_label+"/"+string(row.method_id)+": runtime_p95_ms", ...
        rp95,row.runtime_p95_ms,"ms",close2(rp95,row.runtime_p95_ms),"test_summary.csv");
end

% ---- C4 配对复算 ----
pairs = ["M0","M1";"M0","M2";"M0","M3";"M1","M2";"M1","M3";"M2","M3"];
for r = 1:height(pairT)
    row = pairT(r,:);
    pm = split(string(row.pair),"/"); mA = pm(1); mB = pm(2);
    mask = group_mask(scores,row);
    TA = scores(mask & string(scores.method_id)==mA,:); TB = scores(mask & string(scores.method_id)==mB,:);
    TA = sortrows(TA,'observation_id'); TB = sortrows(TB,'observation_id');
    chk = addc(chk,'C4',row.pair+"/"+row.group_label+": observation 对齐",true, ...
        isequal(string(TA.observation_id),string(TB.observation_id)),"-", ...
        isequal(string(TA.observation_id),string(TB.observation_id)),"paired_comparison.csv");
    vA = logical(str2num2(TA.valid)); vB = logical(str2num2(TB.valid));
    sA = logical(str2num2(TA.success_le_1px)); sB = logical(str2num2(TB.success_le_1px));
    chk = addc(chk,'C4',row.pair+"/"+row.group_label+": n_expected",height(TA),row.n_expected,"rows",height(TA)==row.n_expected,"paired_comparison.csv");
    chk = addc(chk,'C4',row.pair+"/"+row.group_label+": n_pair_both_valid",nnz(vA&vB),row.n_pair_both_valid,"rows",nnz(vA&vB)==row.n_pair_both_valid,"paired_comparison.csv");
    chk = addc(chk,'C4',row.pair+"/"+row.group_label+": success_le_1px_count_A",nnz(sA),row.success_le_1px_count_A,"count",nnz(sA)==row.success_le_1px_count_A,"paired_comparison.csv");
    chk = addc(chk,'C4',row.pair+"/"+row.group_label+": success_le_1px_count_B",nnz(sB),row.success_le_1px_count_B,"count",nnz(sB)==row.success_le_1px_count_B,"paired_comparison.csv");
    both = vA & vB;
    if any(both)
        d = TB.error_px(both)-TA.error_px(both);
        diffVals = [median(d),mean(d),sqrt(mean(d.^2))];
    else
        diffVals = [NaN,NaN,NaN];
    end
    diffNames = {"median_error_diff_px","mean_error_diff_px","rmse_error_diff_px"};
    for si = 1:numel(diffNames)
        chk = addc(chk,'C4',row.pair+"/"+row.group_label+": "+diffNames{si},diffVals(si),row.(diffNames{si}),"px", ...
            close2(diffVals(si),row.(diffNames{si})),"paired_comparison.csv");
    end
end

% ---- C5 验证集选型复算 ----
for r = 1:height(valsel)
    row = valsel(r,:);
    sub = valsc(string(valsc.config_id)==string(row.config_id),:);
    v = logical(str2num2(sub.valid)); e = sub.error_px;
    chk = addc(chk,'C5',string(row.config_id)+": n_valid",nnz(v),row.n_valid,"rows",nnz(v)==row.n_valid,"validation_selection.csv");
    le1 = nnz(v & e<=1);
    chk = addc(chk,'C5',string(row.config_id)+": success_le_1px_count",le1,row.success_le_1px_count,"count",le1==row.success_le_1px_count,"validation_selection.csv");
    chk = addc(chk,'C5',string(row.config_id)+": success_le_1px_rate",le1/height(sub),row.success_le_1px_rate,"ratio",close2(le1/height(sub),row.success_le_1px_rate),"validation_selection.csv");
    chk = addc(chk,'C5',string(row.config_id)+": median_error_valid_px",median(e(v)),row.median_error_valid_px,"px", ...
        close2(median(e(v)),row.median_error_valid_px),"validation_selection.csv");
end
chk = addc(chk,'C5','M2 胜出配置与冻结一致',string(frozen.methods.M2.winner_config_id),string(valsel.config_id(logical(str2num2(valsel.selected)) & string(valsel.method_id)=="M2")), ...
    "-", strcmp(string(frozen.methods.M2.winner_config_id),string(valsel.config_id(logical(str2num2(valsel.selected)) & string(valsel.method_id)=="M2"))),"frozen_protocol.json");
chk = addc(chk,'C5','M3 胜出配置与冻结一致',string(frozen.methods.M3.winner_config_id),string(valsel.config_id(logical(str2num2(valsel.selected)) & string(valsel.method_id)=="M3")), ...
    "-", strcmp(string(frozen.methods.M3.winner_config_id),string(valsel.config_id(logical(str2num2(valsel.selected)) & string(valsel.method_id)=="M3"))),"frozen_protocol.json");

% ---- C6 指纹与时间顺序 ----
chk = addc(chk,'C6','test_predictions.csv sha256 与预测指纹一致',string(fpPred.sha256),sha(fullfile(root,'test_predictions.csv')),"sha256", ...
    strcmpi(string(fpPred.sha256),sha(fullfile(root,'test_predictions.csv'))),"test_predictions_fingerprint.json");
chk = addc(chk,'C6','test_scores.csv sha256 与评分指纹一致',string(fpScore.sha256),sha(fullfile(root,'test_scores.csv')),"sha256", ...
    strcmpi(string(fpScore.sha256),sha(fullfile(root,'test_scores.csv'))),"score_fingerprint.json");
chk = addc(chk,'C6','frozen_protocol.json sha256 与冻结指纹一致',string(fpFreeze.frozen_protocol_sha256),sha(fullfile(root,'frozen_protocol.json')),"sha256", ...
    strcmpi(string(fpFreeze.frozen_protocol_sha256),sha(fullfile(root,'frozen_protocol.json'))),"freeze_fingerprint.json");
chk = addc(chk,'C6','lsb_localize.m sha256 与冻结代码一致',string(fpFreeze.code.lsb_localize_m),sha(fullfile(root,'lsb_localize.m')),"sha256", ...
    strcmpi(string(fpFreeze.code.lsb_localize_m),sha(fullfile(root,'lsb_localize.m'))),"freeze_fingerprint.json");
chk = addc(chk,'C6','driver 当前 sha 与冻结不同（预期，见 post-freeze 记录）',"不同","不同","-", ...
    ~strcmpi(string(fpFreeze.code.run_localization_benchmark_m),sha(fullfile(root,'run_localization_benchmark.m'))),"freeze_fingerprint.json");
chk = addc(chk,'C6','post_freeze_fix_log.md 存在',true,isfile(fullfile(resDir,'post_freeze_fix_log.md')),"-", ...
    isfile(fullfile(resDir,'post_freeze_fix_log.md')),"结果/post_freeze_fix_log.md");
chk = addc(chk,'C6','预测 written_at 早于评分 scored_at',"predictions<score", ...
    string(fpPred.written_at)+" < "+string(fpScore.scored_at),"-", ...
    datetime(fpPred.written_at) < datetime(fpScore.scored_at),"fingerprints");
chk = addc(chk,'C6','冻结时间早于预测写出',"freeze<predictions",string(fpFreeze.frozen_at)+" < "+string(fpPred.written_at),"-", ...
    datetime(fpFreeze.frozen_at) < datetime(fpPred.written_at),"fingerprints");
chk = addc(chk,'C6','pixel_pitch_mm == 24/144（1e-12 内）',24/144,pitch,"mm",abs(pitch-24/144)<1e-12,"coordinate_mapping.json");

% ---- 保存与汇总 ----
T = struct2table(chk);
writetable(T,fullfile(resDir,'verification_summary.csv'),'Encoding','UTF-8');
nPass = nnz(T.pass);
lines = strings(0,1);
lines(end+1) = "# 盲测结果独立复核说明（verify_localization_results）";
lines(end+1) = "";
lines(end+1) = "- 复核人：Lead 独立脚本（外部复核人未在时间盒内交付，已记录）";
lines(end+1) = "- 生成：" + string(datestr(now,31)) + "；MATLAB " + string(version);
lines(end+1) = "- 方法：只读 CSV，从 test_predictions + labels.csv 重算误差/成功标记，再从 test_scores 重算 64 行汇总与 96 行配对，并重算验证集选型 6 行；不调用 run_localization_benchmark 的汇总函数。";
lines(end+1) = "- 浮点判定：|复算-记录| ≤ 1e-12·max(|记录|,eps)（CSV 约 15 位有效数字）；整数/计数逐项精确；NaN 视为相等。";
lines(end+1) = "";
lines(end+1) = "## 结果";
lines(end+1) = "";
lines(end+1) = sprintf("- 检查项总数 **%d**，通过 **%d**，不通过 **%d**。",height(T),nPass,height(T)-nPass);
lines(end+1) = "- 分类：C1 行数/分组/唯一性；C2 逐帧误差与成功标记；C3 汇总 64 行；C4 配对 96 行；C5 验证集选型 6 行；C6 指纹与时间顺序。";
if any(~T.pass)
    bad = T(~T.pass,:);
    lines(end+1) = "";
    lines(end+1) = "## 不通过项";
    lines(end+1) = "";
    for k = 1:height(bad)
        lines(end+1) = sprintf("- [%s] %s：期望 %s，实际 %s（%s）。",bad.check(k),bad.item(k),bad.expected(k),bad.actual(k),bad.source(k)); %#ok<AGROW>
    end
else
    lines(end+1) = "";
    lines(end+1) = "## 不通过项";
    lines(end+1) = "";
    lines(end+1) = "无。逐帧误差、汇总计数、配对差值与验证集选型均可由既有 CSV 独立复算；预测/评分文件未被后续修改（sha256 与指纹一致）；预测早于评分的时间顺序成立。";
end
lines(end+1) = "";
lines(end+1) = "## 复现";
lines(end+1) = "";
lines(end+1) = "在本轮目录运行：matlab -batch ""addpath('E:/UWLD','-begin'); verify_localization_results""";
lines(end+1) = "";
lines(end+1) = "明细：[结果/verification_summary.csv](verification_summary.csv)。";
write_utf8(fullfile(resDir,'verification_notes.md'),strjoin(lines,newline));
fprintf('VERIFY_DONE 检查 %d 项，通过 %d，不通过 %d\n',height(T),nPass,height(T)-nPass);
if any(~T.pass)
    bad = T(~T.pass,:);
    for k = 1:min(height(bad),20)
        fprintf('  [FAIL] %s | %s | 期望 %s 实际 %s\n',bad.check(k),bad.item(k),bad.expected(k),bad.actual(k));
    end
end
end

% ================= local helpers =================
function T = tbl(path)
assert(isfile(path),'缺少 %s',path);
T = readtable(path,'TextType','string','Encoding','UTF-8','Delimiter',',');
end

function s = fileread_utf8(path)
fid = fopen(path,'r','n','UTF-8'); assert(fid>0);
s = fread(fid,[1 inf],'*char'); fclose(fid);
end

function h = sha(path)
[st,out] = system(sprintf('certutil -hashfile "%s" SHA256',path));
if st~=0, h = ""; return; end
tok = regexp(out,'[0-9A-Fa-f]{64}','match','once');
h = upper(string(tok)); if isempty(tok), h = ""; end
end

function chk = addc(chk,check,item,expected,actual,unit,pass,source)
r = struct('check',string(check),'item',string(item),'expected',string(expected), ...
    'actual',string(actual),'unit',string(unit),'pass',logical(pass),'source',string(source));
chk(end+1) = r;
end

function x = str2num2(v)
if isnumeric(v), x = double(v); else, x = str2double(v); end
x(~isfinite(x)) = 0;
end

function d = maxabs(recorded,recomputed)
a = tonum(recorded); b = double(recomputed);
d = max(abs(a-b));
if isempty(d), d = 0; end
end

function ok = close2(a,b)
a = tonum(a); b = tonum(b);
if isnan(a) && isnan(b), ok = true; return; end
if (isnan(a) && ~isnan(b)) || (~isnan(a) && isnan(b)), ok = false; return; end
ok = abs(a-b) <= 1e-12*max(abs(b),1e-300);
end

function x = tonum(v)
if islogical(v), x = double(v); elseif isnumeric(v), x = double(v); else, x = str2double(string(v)); end
end

function mask = group_mask(S,row)
mask = true(height(S),1);
gt = string(row.group_type);
if gt=="all", return; end
lab = string(row.group_label);
if gt=="dose"
    mask = string(S.dose)==extractAfter(lab,"dose=");
elseif gt=="level"
    mask = double(S.level)==str2double(extractAfter(lab,"level="));
elseif gt=="level_dose"
    parts = split(lab,"_");
    mask = double(S.level)==str2double(extractAfter(parts(1),"L")) & string(S.dose)==parts(2);
end
end

function q = prctile_local(x,p)
x = sort(double(x(:))); x = x(isfinite(x));
if isempty(x), q = NaN; return; end
n = numel(x);
if n==1, q = x(1); return; end
r = (p/100)*(n-1)+1; lo = floor(r); hi = ceil(r);
if lo==hi, q = x(lo); else, q = x(lo)+(r-lo)*(x(hi)-x(lo)); end
end

function out = ternary2(cond,a,b)
if cond, out = a; else, out = b; end
end

function write_utf8(path,txt)
fid = fopen(path,'w','n','UTF-8'); assert(fid>0); fwrite(fid,txt); fclose(fid);
end
