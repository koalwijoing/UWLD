function out = uwld_localize(image_w, x, config, frameIdx)
% UWLD_LOCALIZE 由接收面每像素功率生成相机观测并计算传统质心。
% 参数 image_w 的行对应 y，列对应 x，两轴使用同一个升序像素中心向量 x (m)。
% config.dose 可选 high、medium 或 low。frameIdx 从 1 开始。
% 输出 estimates_m 的第一行是全窗质心，第二行是峰值连通质心。
% 对应 6F 定位基线.py 的 synthesize、detect 和 weighted_center。

arguments
    image_w (:,:) double {mustBeReal, mustBeFinite, mustBeNonnegative}
    x (1,:) double {mustBeReal, mustBeFinite}
    config (1,1) struct = struct()
    frameIdx (1,1) double {mustBeInteger, mustBePositive} = 1
end

if numel(x) < 3 || ~isequal(size(image_w), [numel(x), numel(x)])
    error('UWLD:CameraGrid', '光斑图矩阵大小须与像素中心坐标匹配，至少为 3×3。');
end
pitch = (x(end) - x(1)) / (numel(x) - 1);
if pitch <= 0 || any(abs(diff(x) - pitch) > 1e-9 * pitch)
    error('UWLD:CameraGrid', '相机像素中心须为升序等距坐标。');
end

defaults = struct('dose', "medium", 'seed', 638000, 'level', 0, ...
    'noise_enabled', true, 'noise_seed', 650671, 'gain_e_per_w', [], ...
    'background_e_per_pixel', 12, 'gaussian_read_noise_sd_e', 4, ...
    'border_pixels', 8, 'connected_threshold_peak_fraction', 0.06, ...
    'connected_threshold_noise_sd_factor', 4);
name = fieldnames(defaults);
for j = 1:numel(name)
    if ~isfield(config, name{j})
        config.(name{j}) = defaults.(name{j});
    end
end
dose = string(config.dose);
doseIndex = find(["high", "medium", "low"] == dose, 1);
if isempty(doseIndex)
    error('UWLD:CameraDose', '相机信号档须为 high、medium 或 low。');
end
levelIndex = find([0, 3, 6] == config.level, 1);
if isempty(levelIndex)
    error('UWLD:CameraLevel', '相机噪声配对支持 0、3、6 级子谐波。');
end
validateattributes(config.seed, {'numeric'}, {'scalar','integer','nonnegative','<',2^32});
validateattributes(config.noise_seed, {'numeric'}, {'scalar','integer','nonnegative','<',2^32});
validateattributes(config.noise_enabled, {'logical','numeric'}, {'scalar','binary'});
validateattributes(config.background_e_per_pixel, {'numeric'}, {'scalar','real','finite','nonnegative'});
validateattributes(config.gaussian_read_noise_sd_e, {'numeric'}, {'scalar','real','finite','nonnegative'});
validateattributes(config.border_pixels, {'numeric'}, {'scalar','integer','positive'});
validateattributes(config.connected_threshold_peak_fraction, {'numeric'}, {'scalar','real','finite','>=',0,'<',1});
validateattributes(config.connected_threshold_noise_sd_factor, {'numeric'}, {'scalar','real','finite','nonnegative'});
gains = [5e9, 5e8, 5e7];
gain = gains(doseIndex);
if ~isempty(config.gain_e_per_w)
    validateattributes(config.gain_e_per_w, {'numeric'}, {'scalar','real','finite','positive'});
    gain = config.gain_e_per_w;
end

truth = center(image_w, x);
if isfield(config, 'truth_m')
    validateattributes(config.truth_m, {'numeric'}, {'real','size',[1 2]});
    truth = config.truth_m;
end
expectedElectrons = gain * image_w + config.background_e_per_pixel;
if any(~isfinite(expectedElectrons(:))) || any(expectedElectrons(:) > 1e12)
    error('UWLD:CameraElectrons', '相机每像素期望电子数须为有限值且不超过 1e12。');
end
image_e = expectedElectrons;
if config.noise_enabled
    % 每帧独立子流用于任意帧回放。相同工况种子和信号档跨级共享读出噪声。
    seed = mod(double(config.noise_seed) + double(config.seed), 2^32);
    base = 1 + 12 * (frameIdx - 1) + 4 * (doseIndex - 1);
    stream = RandStream('mrg32k3a', 'Seed', seed);
    stream.Substream = base;
    readNoise = config.gaussian_read_noise_sd_e * randn(stream, size(image_w));
    stream.Substream = base + levelIndex;
    image_e = poissonDraw(expectedElectrons, stream) + readNoise;
end

% 小网格时保证边带内仍有至少一个像素的有效内部区域。
n = numel(x);
band = min(config.border_pixels, floor((n - 1)/2));
inside = false(n);
inside((band+1):(n-band), (band+1):(n-band)) = true;
borderValues = image_e(~inside);
background = median(borderValues);
robustSd = 1.4826 * median(abs(borderValues - background));
positive = max(image_e - background, 0);

% Python np.argmax 用行优先索引，保留相同的平峰决策。
rowMajor = positive.';
[peak, peakIndex] = max(rowMajor(:));
[peakCol, peakRow] = ind2sub(size(rowMajor), peakIndex);
threshold = max(config.connected_threshold_noise_sd_factor * robustSd, ...
    config.connected_threshold_peak_fraction * peak);
core = false(n);
if peak > threshold
    core = growCore(positive > threshold, peakRow, peakCol);
end
estimates = [center(positive, x); center(positive .* core, x)];
delta = estimates - truth;
out = struct('image_e', image_e, 'positive_e', positive, 'truth_m', truth, ...
    'estimates_m', estimates, 'error_px', hypot(delta(:,1), delta(:,2)) / pitch, ...
    'background_e', background, 'border_noise_sd_e', robustSd, ...
    'threshold_e', threshold, 'core_mask', core, 'pixel_pitch_m', pitch, ...
    'dose', dose, 'gain_e_per_w', gain, 'border_pixels', band);
end

function xy = center(power, x)
mass = sum(power, 'all');
if mass > 0
    xy = [sum(power, 1) * x.', sum(power, 2).' * x.'] / mass;
else
    xy = [NaN NaN];
end
end

function visited = growCore(mask, startRow, startCol)
% 只遍历峰值所属的八邻域，保留阈值以上像素的原灰度权重。
n = size(mask, 1);
visited = false(n);
queue = zeros(nnz(mask), 1);
start = startRow + (startCol - 1) * n;
queue(1) = start;
visited(start) = true;
head = 1;
tail = 1;
while head <= tail
    current = queue(head);
    row = mod(current - 1, n) + 1;
    col = floor((current - 1) / n) + 1;
    for c = max(1, col-1):min(n, col+1)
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

function counts = poissonDraw(lambda, stream)
% 小期望值用逆分布抽样。大期望值用 Hörmann (1993) 的 PTRS。
% https://doi.org/10.1016/0167-6687(93)90997-4
counts = zeros(size(lambda));
small = find(lambda > 0 & lambda < 30);
rate = lambda(small);
remaining = rand(stream, numel(small), 1);
probability = exp(-rate);
k = 0;
while ~isempty(small)
    remaining = remaining - probability;
    chosen = remaining <= 0;
    counts(small(chosen)) = k;
    small = small(~chosen);
    rate = rate(~chosen);
    remaining = remaining(~chosen);
    k = k + 1;
    probability = probability(~chosen) .* rate / k;
end

pending = find(lambda >= 30);
rate = lambda(pending);
b = 0.931 + 2.53 * sqrt(rate);
a = -0.059 + 0.02483 * b;
alpha = 1.1239 + 1.1328 ./ (b - 3.4);
vR = 0.9277 - 3.6224 ./ (b - 2);
logRate = log(rate);
while ~isempty(pending)
    u = rand(stream, numel(pending), 1) - 0.5;
    v = rand(stream, numel(pending), 1);
    us = 0.5 - abs(u);
    sample = floor((2 * a ./ us + b) .* u + rate + 0.43);
    accepted = sample >= 0 & us >= 0.07 & v <= vR;
    verify = sample >= 0 & ~accepted & ~(us < 0.013 & v > us);
    k = sample(verify);
    left = log(v(verify) .* alpha(verify) ./ (a(verify) ./ us(verify).^2 + b(verify)));
    right = -rate(verify) + k .* logRate(verify) - gammaln(k + 1);
    accepted(verify) = left <= right;
    counts(pending(accepted)) = sample(accepted);
    pending = pending(~accepted);
    a = a(~accepted);
    b = b(~accepted);
    alpha = alpha(~accepted);
    vR = vR(~accepted);
    rate = rate(~accepted);
    logRate = logRate(~accepted);
end
end

