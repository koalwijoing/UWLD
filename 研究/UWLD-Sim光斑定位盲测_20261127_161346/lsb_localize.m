function [pred, diag] = lsb_localize(image_e, cfg)
%LSB_LOCALIZE 单帧光斑定位四法中的 M1/M2/M3，M0 由调用方直接给定固定坐标。
% 定位口径与生产 uwld_localize.m 的定位部分一致：边带 8 px、边带中位数背景、
% 1.4826*MAD 稳健噪声、扣背景后取正、阈值 max(4*sd, frac*peak)、行优先峰值并列、
% 峰值八连通域、正灰度加权质心。M3 为局部轴对齐二维高斯拟合：
% 峰值像素定 ROI；幅度/中心/两轴宽度的初值分别取 ROI 内扣背景峰值、峰值像素、
% 扣背景正灰度二阶矩；背景固定为边带中位数；用原始 ROI 像素（保留负读数）做
% 非线性最小二乘（lsqnonlin，有界参数，固定迭代与函数评估上限）。
%
% 坐标：输入为相机读数矩阵（行=物理 −y 方向，列=物理 +x 方向）；
% 输出 pred.col0/pred.row0 为原图连续坐标 [col0,row0]，左上角 [0,0]，列向右、行向下，
% 即“1 基像素中心索引减 1”，值域 [0, size-1]。
%
% cfg 必需字段：
%   method ("M1"|"M2"|"M3"), config_id, border_pixels, noise_sd_factor, peak_fraction,
%   roi_radius, fit_max_iter, fit_max_fun_evals, fit_width_init_px, fit_abs_param_limit
arguments
    image_e double {mustBeReal, mustBeFinite}
    cfg (1,1) struct
end
[chrom, cw] = size(image_e);
assert(cw >= 3 && chrom >= 3, '图像至少 3x3。');
band = min(cfg.border_pixels, floor((min([chrom cw]) - 1)/2));
inside = false(chrom, cw);
inside((band+1):(chrom-band), (band+1):(cw-band)) = true;
borderValues = image_e(~inside);
background = median(borderValues);
robustSd = 1.4826 * median(abs(borderValues - background));
positive = max(image_e - background, 0);
% 行优先（生产实现把矩阵转置后按列展开）取峰值。
rowMajor = positive.';
[peak, peakIndex] = max(rowMajor(:));
[peakCol1, peakRow1] = ind2sub(size(rowMajor), peakIndex);
threshold = max(cfg.noise_sd_factor*robustSd, cfg.peak_fraction*peak);

diag = struct();
diag.background_e = background;
diag.border_noise_sd_e = robustSd;
diag.peak_e = peak;
diag.threshold_e = threshold;
diag.border_pixels = band;
diag.roi_rows = [NaN NaN];
diag.roi_cols = [NaN NaN];
diag.roi_clipped = false;
diag.fit_exitflag = NaN;
diag.fit_fun_evals = NaN;
diag.fit_iterations = NaN;
diag.fit_amplitude_e = NaN;
diag.fit_width_col_px = NaN;
diag.fit_width_row_px = NaN;
diag.fit_init_width_col_px = NaN;
diag.fit_init_width_row_px = NaN;
diag.fit_param_saturated = false;
[diag.full_col0, diag.full_row0] = centroid_pixels(positive);

pred = struct('valid',false,'col0',NaN,'row0',NaN,'failure_reason',"unknown", ...
    'method',string(cfg.method),'config_id',string(cfg.config_id));
method = upper(string(cfg.method));
switch method
    case "M1"
        if ~(peak > threshold)
            pred.failure_reason = "peak_below_threshold";
            return
        end
        core = grow_core(positive > threshold, peakRow1, peakCol1);
        if ~any(core(:))
            pred.failure_reason = "empty_mask";
            return
        end
        posCore = positive;
        posCore(~core) = 0;
        if sum(posCore,'all') <= 0
            pred.failure_reason = "empty_mask";
            return
        end
        [col1, row1] = centroid_pixels(posCore);
        pred.col0 = col1 - 1;
        pred.row0 = row1 - 1;
        pred.valid = true;
        pred.failure_reason = "";
    case "M2"
        mask = positive > threshold;
        if ~any(mask(:))
            pred.failure_reason = "peak_below_threshold";
            return
        end
        posMask = positive;
        posMask(~mask) = 0;
        if sum(posMask,'all') <= 0
            pred.failure_reason = "empty_mask";
            return
        end
        [col1, row1] = centroid_pixels(posMask);
        pred.col0 = col1 - 1;
        pred.row0 = row1 - 1;
        pred.valid = true;
        pred.failure_reason = "";
    case "M3"
        if ~(peak > threshold)
            pred.failure_reason = "peak_below_threshold";
            return
        end
        rIn = cfg.roi_radius;
        r0 = max(1, peakRow1 - rIn);
        r1 = min(chrom, peakRow1 + rIn);
        c0 = max(1, peakCol1 - rIn);
        c1 = min(cw, peakCol1 + rIn);
        diag.roi_rows = [r0 r1];
        diag.roi_cols = [c0 c1];
        diag.roi_clipped = (r0 > peakRow1 - rIn) || (r1 < peakRow1 + rIn) || ...
            (c0 > peakCol1 - rIn) || (c1 < peakCol1 + rIn);
        roi = image_e(r0:r1, c0:c1);
        if size(roi,1) < 3 || size(roi,2) < 3
            pred.failure_reason = "roi_too_small";
            return
        end
        [fit, ok, reason, fd] = fit_gaussian_roi(roi, background, cfg);
        diag.fit_exitflag = fd.exitflag;
        diag.fit_fun_evals = fd.fun_evals;
        diag.fit_iterations = fd.iterations;
        diag.fit_amplitude_e = fd.amplitude;
        diag.fit_width_col_px = fd.width_col;
        diag.fit_width_row_px = fd.width_row;
        diag.fit_init_width_col_px = fd.init_width_col;
        diag.fit_init_width_row_px = fd.init_width_row;
        diag.fit_param_saturated = fd.saturated;
        if ~ok
            pred.failure_reason = reason;
            return
        end
        % ROI 内 1 基相对坐标 → 原图 1 基 → 零基连续坐标
        pred.col0 = c0 + fit.col - 2;
        pred.row0 = r0 + fit.row - 2;
        if ~isfinite(pred.col0) || pred.col0 < 0 || pred.col0 > cw-1 || ...
                ~isfinite(pred.row0) || pred.row0 < 0 || pred.row0 > chrom-1
            pred.col0 = NaN;
            pred.row0 = NaN;
            pred.failure_reason = "invalid_center";
            return
        end
        pred.valid = true;
        pred.failure_reason = "";
    otherwise
        error('LSB:UnknownMethod', '未知定位方法：%s', string(cfg.method));
end
end

% ---------------------------------------------------------------------
function [col1, row1] = centroid_pixels(pos)
mass = sum(pos, 'all');
if ~(mass > 0) || ~isfinite(mass)
    col1 = NaN;
    row1 = NaN;
    return
end
col1 = double(sum(pos, 1) * (1:size(pos,2)).') / mass;
row1 = double((1:size(pos,1)) * sum(pos, 2)) / mass;
end

function visited = grow_core(mask, startRow, startCol)
% 与生产实现相同的八连通域增长（只遍历峰值所属连通域）。
[n, m] = size(mask);
visited = false(n, m);
queue = zeros(numel(mask), 1);
start = startRow + (startCol - 1) * n;
queue(1) = start;
visited(start) = true;
head = 1;
tail = 1;
while head <= tail
    current = queue(head);
    row = mod(current - 1, n) + 1;
    col = floor((current - 1) / n) + 1;
    for c = max(1, col-1):min(m, col+1)
        for r = max(1, row-1):min(n, row+1)
            index = r + (c - 1) * n;
            if mask(index) && ~visited(index)
                visited(index) = true;
                tail = tail + 1;
                queue(tail) = index;
            end
        end
    end
    head = head + 1;
end
end

% ---------------------------------------------------------------------
function [fit, ok, reason, fd] = fit_gaussian_roi(roi, background, cfg)
% 局部轴对齐二维高斯拟合（lsqnonlin，有界参数）：
%   model(r,c) = background + A*exp(-(c-xc)^2/(2*sx^2) - (r-yc)^2/(2*sy^2))
% 边界：A>=0；xc∈[1,列数]；yc∈[1,行数]；sx∈[0.5,列数)、sy∈[0.5,行数)。
[h, w] = size(roi);
data = double(roi);
pos = data - background;
[~, idx] = max(pos(:));
[rp, cp] = ind2sub([h w], idx);
A0 = max(pos(idx), eps);
% 初值宽度：扣背景正灰度二阶矩（退化时回退 2 px）
m = sum(pos(:));
if m > 0 && isfinite(m)
    cols = 1:w;
    rows = 1:h;
    sx0 = sqrt(sum(sum(pos,1).*(cols-cp).^2)/m);
    sy0 = sqrt(sum((rows-rp).^2.*sum(pos,2).')/m);
    if ~isfinite(sx0) || sx0 <= 0, sx0 = 2; end
    if ~isfinite(sy0) || sy0 <= 0, sy0 = 2; end
else
    sx0 = 2; sy0 = 2;
end
sx0 = min(max(sx0, 0.8), (w-1e-9)/2);
sy0 = min(max(sy0, 0.8), (h-1e-9)/2);
[cc, rr] = meshgrid(1:w, 1:h);
fd = struct('exitflag',NaN,'fun_evals',NaN,'iterations',NaN,'amplitude',NaN, ...
    'width_col',NaN,'width_row',NaN,'init_width_col',sx0,'init_width_row',sy0,'saturated',false);
fit = struct('col',NaN,'row',NaN,'amplitude',NaN,'width_col',NaN,'width_row',NaN);
ok = false;
reason = "";
if exist('lsqnonlin','file') ~= 2
    reason = "optimizer_unavailable";
    return
end
lb = [0, 1, 1, 0.5, 0.5];
ub = [Inf, w, h, w-1e-6, h-1e-6];
p0 = [A0, cp, rp, sx0, sy0];
resid = @(p) reshape(background + p(1)*exp(-((cc-p(2)).^2)./(2*p(4)^2) ...
    - ((rr-p(3)).^2)./(2*p(5)^2)) - data, [], 1);
opts = optimoptions('lsqnonlin','Display','off', ...
    'Algorithm','trust-region-reflective', ...
    'MaxIterations',cfg.fit_max_iter, ...
    'MaxFunctionEvaluations',cfg.fit_max_fun_evals, ...
    'FunctionTolerance',1e-10,'StepTolerance',1e-10);
[p,~,~,exitflag,output] = lsqnonlin(resid,p0,lb,ub,opts);
A = p(1); c = p(2); r = p(3); sx = p(4); sy = p(5);
fd.exitflag = exitflag; fd.iterations = output.iterations; fd.fun_evals = output.funcCount;
fd.amplitude = A; fd.width_col = sx; fd.width_row = sy;
fit = struct('col',c,'row',r,'amplitude',A,'width_col',sx,'width_row',sy);
if exitflag <= 0
    reason = "fit_not_converged";
    return
end
if any(~isfinite([A c r sx sy])) || ~(A > 0)
    reason = "fit_not_converged";
    return
end
satA = A <= 1e-12;
satSx = sx <= 0.5*1.0001 || sx >= (w-1e-6)*0.9999;
satSy = sy <= 0.5*1.0001 || sy >= (h-1e-6)*0.9999;
if satA || satSx || satSy
    fd.saturated = true;
    reason = "invalid_parameters";
    return
end
if sx < 0.5 || sy < 0.5 || sx >= w || sy >= h
    reason = "invalid_parameters";
    return
end
if c < 0.5 || c > w + 0.5 || r < 0.5 || r > h + 0.5
    reason = "invalid_center";
    return
end
ok = true;
end
