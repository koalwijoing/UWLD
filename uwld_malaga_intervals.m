function interval = uwld_malaga_intervals(power_w,beta_max,replicates,block_size)
% 用循环移动块重采样，区间仅作有限序列下的参数稳定性诊断。
arguments
    power_w (:,1) double {mustBeFinite,mustBeNonnegative}
    beta_max (1,1) double {mustBeInteger,mustBePositive} = 16
    replicates (1,1) double {mustBeInteger,mustBeGreaterThanOrEqual(replicates,20)} = 60
    block_size (1,1) double {mustBeInteger,mustBeNonnegative} = 0
end
n = numel(power_w);
if block_size==0
    z = power_w-mean(power_w);
    den = sum(z.^2);
    if den==0
        error('UWLD:MalagaBlocks','功率恒定，无法估计时间相关尺度。');
    end
    max_lag = floor(n/4);
    acf = zeros(1,max_lag);
    for lag = 1:max_lag
        acf(lag) = sum(z(1:end-lag).*z(1+lag:end))/den;
    end
    stop = find(acf<=0,1);
    if isempty(stop), stop = max_lag+1; end
    block_size = max(1,ceil(1+2*sum(acf(1:stop-1))));
end
blocks = floor(n/block_size);
assert(blocks>=8,'UWLD:MalagaBlocks', ...
    '当前序列约有 %d 个长度 %d 的块，样本不足以报告参数区间。',blocks,block_size);
rng_stream = RandStream('mt19937ar','Seed',648021);
values = nan(replicates,3);
boundary = false(replicates,1);
for j = 1:replicates
    offset = randi(rng_stream,n,ceil(n/block_size),1)-1;
    indices = mod(offset+(0:block_size-1),n)+1;
    indices = reshape(indices.',[],1);
    try
        fit = uwld_fit_malaga(power_w(indices(1:n)),beta_max);
        values(j,:) = [fit.alpha,fit.beta,fit.coherent_fraction];
        boundary(j) = fit.search_boundary;
    catch err
        if ~startsWith(err.identifier,'UWLD:Malaga'), rethrow(err); end
    end
end
good = isfinite(values(:,1));
assert(nnz(good)>=.8*replicates,'UWLD:MalagaBlocks','大部分重采样无法拟合。');
sorted = sort(values(good,:),1);
count = size(sorted,1);
interval = struct('limits',sorted([max(1,floor(.025*count)),min(count,ceil(.975*count))],:), ...
    'columns',["alpha","beta","coherent_fraction"],'block_size',block_size, ...
    'block_count',blocks,'replicates',replicates,'valid_replicates',count, ...
    'boundary_fraction',mean(boundary(good)),'rng_seed',648021);
end
