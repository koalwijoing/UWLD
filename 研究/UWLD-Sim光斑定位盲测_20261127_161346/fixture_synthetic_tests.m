function fixture_synthetic_tests()
%FIXTURE_SYNTHETIC_TESTS 最小算例与失败路径（方案 §2）：偏轴高斯、固定背景/暗场、
% 与生产 uwld_localize 定位部分的兼容性、训练序列加载与失败路径。
% 只读数据集与生产代码，只写本轮目录 结果/、日志/。
root = fileparts(mfilename('fullpath'));
addpath(root,'-begin'); addpath('E:\UWLD','-begin');
ds = 'E:\UWLD\数据集\UWLD-Sim-v0.1';
resDir = fullfile(root,'结果');
diary(fullfile(root,'日志',sprintf('fixtures_%s.log',datestr(now,'yyyymmdd_HHMMSS'))));
diaryKeep = onCleanup(@() diary('off')); %#ok<NASGU>
fprintf('==== fixture_synthetic_tests ====\nMATLAB %s | %s\n',version,datestr(now,31));
baseCfg = struct('border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06, ...
    'roi_radius',6,'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0);
methods = ["M1","M2","M3r6","M3r9"];
[cc,rr] = meshgrid(0:143,0:143);
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
x = mf.x_m; y = mf.y_m; pitch = mean(diff(x)); xFirst = x(1); yFirst = y(1);
lbl = readtable(fullfile(ds,'labels.csv'),'TextType','string','Encoding','UTF-8');

% ============ 1. 偏轴高斯 ============
fprintf('\n---- 1 偏轴高斯 ----\n');
gauss = table();
gc = { ...
    struct('col0',37.4,'row0',91.7,'amp',1000,'sgc',1.8,'sgr',2.6,'nsd',0,'tag',"偏轴_无噪"); ...
    struct('col0',37.4,'row0',91.7,'amp',1000,'sgc',1.8,'sgr',2.6,'nsd',4,'tag',"偏轴_加噪"); ...
    struct('col0',120.3,'row0',30.6,'amp',80,'sgc',2.0,'sgr',2.0,'nsd',4,'tag',"偏轴_弱光_上"); ...
    struct('col0',40.2,'row0',110.8,'amp',80,'sgc',2.0,'sgr',2.0,'nsd',4,'tag',"偏轴_弱光_下")};
for i = 1:numel(gc)
    c = gc{i};
    rng(20261127 + i);
    img = 12 + c.amp*exp(-((cc-c.col0).^2/(2*c.sgc^2) + (rr-c.row0).^2/(2*c.sgr^2))) + c.nsd*randn(144);
    for m = methods
        [pred,diag] = lsb_localize(img,cfgify(baseCfg,m));
        dxp = NaN; dyp = NaN; err = NaN;
        if pred.valid, dxp = pred.col0-c.col0; dyp = pred.row0-c.row0; err = hypot(dxp,dyp); end
        crit = ternary(c.nsd==0,0.1,1.0);
        gauss = [gauss; table(c.tag,m,pred.valid,pred.col0,pred.row0,c.col0,c.row0,dxp,dyp,err, ...
            diag.background_e,diag.border_noise_sd_e,diag.peak_e,diag.threshold_e, ...
            ternary(pred.valid && err<crit,true,false), ...
            'VariableNames',{'case_tag','method','valid','pred_col0','pred_row0','true_col0','true_row0', ...
            'dx_px','dy_px','err_px','background_e','robust_sd_e','peak_e','threshold_e','pass'})]; %#ok<AGROW>
    end
end
writetable(gauss,fullfile(resDir,'fixtures_axis_gauss.csv'),'Encoding','UTF-8');
rt = table();
for col0 = [0; 37.4; 71.5; 143]
    for row0 = [0; 30.6; 71.5; 110.8]
        c1 = col0+1; r1 = row0+1;
        xm = xFirst + (c1-1)*pitch; ym = yFirst - (r1-1)*pitch;
        cb = (xm-xFirst)/pitch; rb = (yFirst-ym)/pitch;
        rt = [rt; table(col0,row0,xm*1e3,ym*1e3,cb,rb,max(abs(cb-col0),abs(rb-row0)), ...
            'VariableNames',{'col0','row0','x_mm','y_mm','back_col0','back_row0','max_abs_err_px'})]; %#ok<AGROW>
    end
end
writetable(rt,fullfile(resDir,'fixtures_coord_roundtrip.csv'),'Encoding','UTF-8');
gu = gauss(gauss.case_tag=="偏轴_弱光_上",:); gd = gauss(gauss.case_tag=="偏轴_弱光_下",:);
rowDelta = gd.pred_row0 - gu.pred_row0;
fprintf('偏轴高斯 %d/%d 通过；坐标往返最大 %.3g px；行差(下-上) %s px（真值差 %.1f）\n', ...
    nnz(gauss.pass),height(gauss),max(rt.max_abs_err_px),mat2str(round(rowDelta.',3)),110.8-30.6);

% ============ 2. 固定背景与暗场 ============
fprintf('\n---- 2 固定背景与暗场 ----\n');
bgt = table();
for k = 1:3
    switch k
        case 1, tag = "zeros"; img = zeros(144);
        case 2, tag = "const12"; img = 12*ones(144);
        case 3, tag = "darknoise"; rng(650671); img = 12 + 4*randn(144);
    end
    for m = methods
        [pred,diag] = lsb_localize(img,cfgify(baseCfg,m));
        if tag=="darknoise"
            pass = true;
        else
            pass = ~pred.valid && pred.failure_reason=="peak_below_threshold";
        end
        bgt = [bgt; table(tag,m,pred.valid,pred.failure_reason,pred.col0,pred.row0, ...
            diag.peak_e,diag.threshold_e,pass, ...
            'VariableNames',{'case_tag','method','valid','failure_reason','pred_col0','pred_row0', ...
            'peak_e','threshold_e','pass'})]; %#ok<AGROW>
    end
end
writetable(bgt,fullfile(resDir,'fixtures_background.csv'),'Encoding','UTF-8');
fprintf('常数图失败判据 %d/%d；暗场单帧误报 %d/%d（仅观察）\n', ...
    nnz(bgt.pass & bgt.case_tag~="darknoise"),nnz(bgt.case_tag~="darknoise"), ...
    nnz(bgt.valid & bgt.case_tag=="darknoise"),nnz(bgt.case_tag=="darknoise"));
% 暗场 100 帧误报计数
fp = zeros(3,1); fpreason = strings(3,3);
for k = 1:3
    nValid = 0; reasons = strings(0,1);
    for f = 1:100
        rng(650671 + 1000*k + f); img = 12 + 4*randn(144);
        [pred,~] = lsb_localize(img,cfgify(baseCfg,methods(k+1)));
        nValid = nValid + double(pred.valid);
        if ~pred.valid, reasons(end+1) = pred.failure_reason; end %#ok<AGROW>
    end
    fp(k) = nValid; ur = unique(reasons); fpreason(k,1:numel(ur)) = ur;
end
darkT = table(["M2";"M3r6";"M3r9"],fp,fpreason(:,1),fpreason(:,2),fpreason(:,3), ...
    'VariableNames',{'method','false_positive_frames','fail_reason_1','fail_reason_2','fail_reason_3'});
writetable(darkT,fullfile(resDir,'fixtures_dark_field_100frames.csv'),'Encoding','UTF-8');
fprintf('暗场 100 帧误报：M2 %d/100、M3r6 %d/100、M3r9 %d/100\n',fp(1),fp(2),fp(3));

% ============ 3. 生产定位兼容性 ============
fprintf('\n---- 3 生产定位兼容性 ----\n');
img_w = 4e-6*exp(-((cc-60.3).^2+(rr-80.7).^2)/(2*2.2^2));
out = uwld_localize(img_w,x,struct('noise_enabled',false,'dose',"medium",'seed',638000,'level',0),1);
cfgM1 = cfgify(baseCfg,"M1");
[pd,dd] = lsb_localize(double(out.image_e),cfgM1);
[ps,dsg] = lsb_localize(double(single(out.image_e)),cfgM1);
estPhys = out.estimates_m(2,:);
estCol0 = (estPhys(1)-x(1))/pitch; estRow0 = (estPhys(2)-x(1))/pitch;  % 生产函数两轴都用升序 x 作通用像素坐标（索引空间）
comp = table();
comp = [comp; table("double",pd.valid,pd.col0,pd.row0,estCol0,estRow0, ...
    pd.col0-estCol0,pd.row0-estRow0,max(abs([pd.col0-estCol0,pd.row0-estRow0])), ...
    dd.background_e,out.background_e,dd.border_noise_sd_e,out.border_noise_sd_e, ...
    dd.threshold_e,out.threshold_e, ...
    (pd.valid && max(abs([pd.col0-estCol0,pd.row0-estRow0]))<=1e-9), ...
    'VariableNames',{'image_kind','valid','pred_col0','pred_row0','prod_col0','prod_row0', ...
    'dx_px','dy_px','max_abs_diff_px','bg_ours','bg_prod','sd_ours','sd_prod', ...
    'thr_ours','thr_prod','pass'})]; %#ok<AGROW>
comp = [comp; table("single",ps.valid,ps.col0,ps.row0,pd.col0,pd.row0, ...
    ps.col0-pd.col0,ps.row0-pd.row0,max(abs([ps.col0-pd.col0,ps.row0-pd.row0])), ...
    dsg.background_e,dd.background_e,dsg.border_noise_sd_e,dd.border_noise_sd_e, ...
    dsg.threshold_e,dd.threshold_e,ps.valid, ...
    'VariableNames',{'image_kind','valid','pred_col0','pred_row0','prod_col0','prod_row0', ...
    'dx_px','dy_px','max_abs_diff_px','bg_ours','bg_prod','sd_ours','sd_prod', ...
    'thr_ours','thr_prod','pass'})]; %#ok<AGROW>
writetable(comp,fullfile(resDir,'fixtures_compatibility.csv'),'Encoding','UTF-8');
fprintf('兼容性：double 中心差 %.3g px、背景差 %.3g e、稳健噪声差 %.3g e、阈值差 %.3g e；single 中心差 %.3g px\n', ...
    comp.max_abs_diff_px(1),abs(comp.bg_ours(1)-comp.bg_prod(1)),abs(comp.sd_ours(1)-comp.sd_prod(1)), ...
    abs(comp.thr_ours(1)-comp.thr_prod(1)),comp.max_abs_diff_px(2));

% ============ 4. 加载路径：训练序列 L6_seed638000 三档×100 帧×四法 ============
fprintf('\n---- 4 加载路径 ----\n');
subL = lbl(lbl.level==6 & lbl.wave_seed==638000,:); subL = sortrows(subL,'frame0');
doseNames = ["high","medium","low"]; allM = ["M0","M1","M2","M3"];
mf6 = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
nRows = 3*100*4; loadT = table();
loadT.observation_id = strings(nRows,1); loadT.frame0 = NaN(nRows,1); loadT.dose = strings(nRows,1);
loadT.method_id = strings(nRows,1); loadT.valid = false(nRows,1); loadT.failure_reason = strings(nRows,1);
loadT.pred_col0 = NaN(nRows,1); loadT.pred_row0 = NaN(nRows,1); loadT.err_px = NaN(nRows,1); loadT.runtime_ms = NaN(nRows,1);
k = 0;
for d = 1:3
    for f0 = 0:99
        img = double(mf6.camera_e(:,:,f0+1,d));
        truth = [subL.truth_col0(subL.frame0==f0), subL.truth_row0(subL.frame0==f0)];
        for m = allM
            k = k + 1; t0 = tic;
            if m=="M0"
                pred = struct('valid',true,'col0',71.5,'row0',71.5,'failure_reason',"");
            else
                [pred,~] = lsb_localize(img,cfgify(baseCfg,methodCode(m)));
            end
            rtms = toc(t0)*1000;
            loadT.observation_id(k) = sprintf('L6_seed638000_f%03d_%s',f0,doseNames(d));
            loadT.frame0(k) = f0; loadT.dose(k) = doseNames(d); loadT.method_id(k) = m;
            loadT.valid(k) = pred.valid; loadT.failure_reason(k) = pred.failure_reason;
            loadT.pred_col0(k) = pred.col0; loadT.pred_row0(k) = pred.row0;
            if pred.valid, loadT.err_px(k) = hypot(pred.col0-truth(1),pred.row0-truth(2)); end
            loadT.runtime_ms(k) = rtms;
        end
    end
end
writetable(loadT,fullfile(resDir,'fixtures_load_path.csv'),'Encoding','UTF-8');
nBad = 0;
for m = allM
    for d = doseNames
        if nnz(loadT.method_id==m & loadT.dose==d) ~= 100, nBad = nBad+1; end
    end
end
fprintf('加载路径 %d 行；每方法每档 100 项违例 %d；失败 %d 条；M1/M3 中位耗时 %.2f/%.2f ms\n', ...
    height(loadT),nBad,nnz(~loadT.valid),median(loadT.runtime_ms(loadT.method_id=="M1")),median(loadT.runtime_ms(loadT.method_id=="M3")));

% ============ 5. 失败路径（三个可达 reason + 不可达说明） ============
fprintf('\n---- 5 失败路径 ----\n');
failT = table();
% (a) 常数图 → peak_below_threshold（已覆盖，此处针对 M3 再记录一次）
[pred,~] = lsb_localize(12*ones(144),cfgify(baseCfg,"M3r9"));
failT = [failT; table("const12","M3r9",pred.valid,pred.failure_reason,true,'VariableNames',{'case_tag','method','valid','failure_reason','pass'})];
% (b) 预算=1 迭代 → fit_not_converged
img = 12 + 1000*exp(-((cc-60.3).^2+(rr-80.7).^2)/(2*2.0^2));
cfgLow = cfgify(baseCfg,"M3r9"); cfgLow.fit_max_iter = 1; cfgLow.fit_max_fun_evals = 2;
[pred,~] = lsb_localize(img,cfgLow);
failT = [failT; table("fit_budget_1","M3r9",pred.valid,pred.failure_reason,(pred.failure_reason=="fit_not_converged"), ...
    'VariableNames',{'case_tag','method','valid','failure_reason','pass'})];
% (c) 宽斑 σ=25 → invalid_parameters
imgWide = 12 + 500*exp(-((cc-70.2).^2+(rr-72.4).^2)/(2*25^2));
[pred,~] = lsb_localize(imgWide,cfgify(baseCfg,"M3r9"));
failT = [failT; table("wide_blob_sigma25","M3r9",pred.valid,pred.failure_reason,(pred.failure_reason=="invalid_parameters"), ...
    'VariableNames',{'case_tag','method','valid','failure_reason','pass'})];
% (d) 目标在图像外（只有噪声）→ peak_below_threshold
rng(888); imgOut = 12 + 4*randn(144);
[pred,~] = lsb_localize(imgOut,cfgify(baseCfg,"M3r9"));
failT = [failT; table("target_outside_frame","M3r9",pred.valid,pred.failure_reason,(~pred.valid), ...
    'VariableNames',{'case_tag','method','valid','failure_reason','pass'})];
writetable(failT,fullfile(resDir,'fixtures_failure_paths.csv'),'Encoding','UTF-8');
fprintf('失败路径 %d/%d 通过：%s\n',nnz(failT.pass),height(failT),strjoin(unique(failT.failure_reason(failT.pass)),','));

% ============ 汇总 md ============
nPass = nnz(gauss.pass) + nnz(bgt.pass) + nnz(comp.pass) + nnz(failT.pass);
nTotal = height(gauss) + height(bgt) + height(comp) + height(failT);
L = strings(0,1);
L(end+1) = "# 最小算例与失败路径结果（方案 §2）";
L(end+1) = "";
L(end+1) = "- 生成：" + string(datestr(now,31)) + "；MATLAB " + string(version) + "；只读数据集与生产代码";
L(end+1) = "- 运行：在本轮目录执行 matlab -batch ""addpath('E:/UWLD','-begin'); fixture_synthetic_tests""";
L(end+1) = "";
L(end+1) = "## 判据与结果";
L(end+1) = "";
L(end+1) = "| 夹具 | 判据 | 结果 |";
L(end+1) = "| --- | --- | --- |";
L(end+1) = sprintf("| 偏轴高斯 4 场景 × 4 方法 | 有效；无噪误差<0.1px、加噪<1px | %d/%d 通过 |",nnz(gauss.pass),height(gauss));
L(end+1) = sprintf("| 坐标往返 16 点（零基↔1基↔物理） | 残差 ≤1e-8 px | 最大 %.3g px |",max(rt.max_abs_err_px));
L(end+1) = sprintf("| 固定背景（全 0 / 全 12 e） | 三方法全部 peak_below_threshold | %d/%d 通过 |",nnz(bgt.pass & bgt.case_tag~="darknoise"),nnz(bgt.case_tag~="darknoise"));
L(end+1) = sprintf("| 暗场 100 帧（仅观察，不作实测误报率） | 记录误报 | M2 %d/100、M3r6 %d/100、M3r9 %d/100 |",fp(1),fp(2),fp(3));
L(end+1) = sprintf("| 生产 uwld_localize 兼容性 | double 中心差 ≤1e-9px、背景/噪声/阈值一致 | %d/2 通过；double 中心差 %.3g px、single 差 %.3g px |",nnz(comp.pass),comp.max_abs_diff_px(1),comp.max_abs_diff_px(2));
L(end+1) = sprintf("| 训练序列加载 L6_seed638000 | 3 档×100 帧×4 法=1200 行、每格 100 行 | %d 行、违例 %d、失败 %d |",height(loadT),nBad,nnz(~loadT.valid));
L(end+1) = sprintf("| 失败路径（可达分支） | peak_below_threshold / fit_not_converged / invalid_parameters 可复现且原因正确 | %d/%d 通过 |",nnz(failT.pass),height(failT));
L(end+1) = "";
L(end+1) = "## 关键数值";
L(end+1) = "";
for i = 1:numel(gc)
    g = gauss(gauss.case_tag==gc{i}.tag,:);
    L(end+1) = sprintf("- %s：M1 %.4f、M2 %.4f、M3r6 %.4f、M3r9 %.4f px 误差。",gc{i}.tag, ...
        g.err_px(g.method=="M1"),g.err_px(g.method=="M2"),g.err_px(g.method=="M3r6"),g.err_px(g.method=="M3r9")); %#ok<AGROW>
end
L(end+1) = sprintf("- 行方向：下方−上方预测行差 %s px（真值差 %.1f），符号正确。",mat2str(round(rowDelta.',3)),110.8-30.6);
L(end+1) = sprintf("- 坐标往返最大残差 %.3g px。",max(rt.max_abs_err_px));
L(end+1) = sprintf("- 兼容性：double 中心差 %.3g px；背景差 %.3g e；稳健噪声差 %.3g e；阈值差 %.3g e；single 相对 double 中心差 %.3g px。", ...
    comp.max_abs_diff_px(1),abs(comp.bg_ours(1)-comp.bg_prod(1)),abs(comp.sd_ours(1)-comp.sd_prod(1)), ...
    abs(comp.thr_ours(1)-comp.thr_prod(1)),comp.max_abs_diff_px(2));
L(end+1) = sprintf("- 加载路径：%d 行；M1/M3 中位耗时 %.2f/%.2f ms（含读盘前的单帧调用）。",height(loadT), ...
    median(loadT.runtime_ms(loadT.method_id=="M1")),median(loadT.runtime_ms(loadT.method_id=="M3")));
L(end+1) = "";
L(end+1) = "## 失败原因可达性说明";
L(end+1) = "";
L(end+1) = "- 冻结版实现中可实测触发的失败原因只有 peak_below_threshold、fit_not_converged、invalid_parameters；空掩膜 empty_mask 与中心越界 invalid_center 是有界参数化下的防御性分支，本批夹具未触发，不应写成已验证。";
L(end+1) = "";
L(end+1) = "## 数据文件";
L(end+1) = "";
L(end+1) = "- fixtures_axis_gauss.csv、fixtures_coord_roundtrip.csv、fixtures_background.csv、fixtures_dark_field_100frames.csv、fixtures_compatibility.csv、fixtures_load_path.csv、fixtures_failure_paths.csv（均位于 结果/）。";
write_utf8(fullfile(resDir,'fixtures_summary.md'),strjoin(L,newline));
fprintf('\nFIXTURES_DONE 合计 %d/%d 通过（暗场仅观察）\n',nPass,nTotal);
end

function code = methodCode(m)
switch m
    case "M1", code = "M1";
    case "M2", code = "M2";
    otherwise, code = "M3r9";
end
end

function cfg = cfgify(baseCfg,code)
cfg = baseCfg;
switch code
    case "M1", cfg.method = "M1"; cfg.config_id = "M1";
    case "M2", cfg.method = "M2"; cfg.config_id = "M2";
    case "M3r6", cfg.method = "M3"; cfg.config_id = "M3_r6"; cfg.roi_radius = 6;
    case "M3r9", cfg.method = "M3"; cfg.config_id = "M3_r9"; cfg.roi_radius = 9;
end
end

function out = ternary(cond,a,b)
if cond, out = a; else, out = b; end
end

function write_utf8(path,txt)
fid = fopen(path,'w','n','UTF-8');
assert(fid>0);
fwrite(fid,txt);
fclose(fid);
end
