function fit = uwld_fit_malaga(power_w,beta_max,require_applicable)
% 拟合正功率条件分布。零功率的比例单列，按时间相关样本解释拟合误差。
if nargin < 2, beta_max = 16; end
if nargin < 3, require_applicable = false; end
validateattributes(power_w,{'numeric'},{'real','finite','vector','nonnegative'});
validateattributes(beta_max,{'numeric'},{'real','scalar','integer','>=',1,'<=',32});
x = double(power_w(:));
positive = x(x>0);
assert(numel(positive)>=20,'UWLD:MalagaSamples','Málaga 拟合至少需要 20 个正功率帧。');
mean_w = mean(positive);
h = sort(positive/mean_w);
assert(h(end)-h(1)>1e-8,'UWLD:MalagaConstant','正功率变化过小，无法有意义地拟合。');

% alpha 的搜索区间用于首轮数值研究，命中边界会明确显示。
alpha_bounds = [.25 128];
minimum_scintillation = (1+1/alpha_bounds(2))*(1+1/beta_max)-1;
if require_applicable
    observed = var(h,1);
    assert(observed>=minimum_scintillation,'UWLD:MalagaApplicability', ...
        '样本闪烁 %.4g，低于当前 Málaga 搜索范围下限 %.4g。在当前范围下不适用。', ...
        observed,minimum_scintillation);
end
limits = log(alpha_bounds);
options = optimset('Display','off','TolX',1e-6,'TolFun',1e-6, ...
    'MaxIter',180,'MaxFunEvals',360);
loss = Inf;
chosen = [NaN,NaN,NaN];
for beta = 1:beta_max
    endpoint = double(beta>1); % beta=1 时两端等效，其余用 Gamma-Gamma 边界。
    [a,score] = fminbnd(@(a) objective([a endpoint],beta),limits(1),limits(2),options);
    best = [a,endpoint];
    for bound = limits
        edge_score = objective([bound endpoint],beta);
        if edge_score < score, score = edge_score; best = [bound endpoint]; end
    end
    if beta>1
        for fraction = [.55 .96]
            [trial,value] = fminsearch(@(parameters) objective(parameters,beta), ...
                [min(limits(2)-.05,max(limits(1)+.05,best(1)-.1)) fraction],options);
            if value<score, best=trial; score=value; end
        end
    end
    if score < loss-1e-8
        loss = score;
        chosen = [exp(best(1)),beta,best(2)];
    end
end
assert(all(isfinite(chosen)),'UWLD:MalagaFit','该功率序列没有得到有限的拟合结果。');
alpha = chosen(1); beta = chosen(2); coherent = chosen(3);
u = log(h);
mu = mean(u);
sigma = std(u,1);
cdf = uwld_malaga_distribution(h,alpha,beta,coherent,'cdf');
lognormal = .5*erfc(-(u-mu)/(sqrt(2)*sigma));
fit = struct('alpha',alpha,'beta',beta,'coherent_fraction',coherent, ...
    'diffuse_fraction',1-coherent,'alpha_bounds',alpha_bounds,'beta_max',beta_max, ...
    'minimum_model_scintillation',minimum_scintillation, ...
    'search_boundary',alpha<=alpha_bounds(1)*1.001 || alpha>=alpha_bounds(2)*.999 || ...
        beta==beta_max, ...
    'mean_positive_w',mean_w,'sample_count',numel(x),'positive_count',numel(h), ...
    'zero_fraction',nnz(x==0)/numel(x),'normalized_power',h, ...
    'empirical_scintillation',var(h,1),'negative_log_likelihood',loss, ...
    'ks_malaga',cdf_distance(cdf),'ks_lognormal',cdf_distance(lognormal), ...
    'lognormal_mu',mu,'lognormal_sigma',sigma);

    function cost = objective(parameters,b)
        a = parameters(1); c = parameters(2);
        if a<limits(1) || a>limits(2) || c<0 || c>1
            cost = Inf;
            return
        end
        cost = -sum(uwld_malaga_distribution(h,exp(a),b,c));
    end

    function distance = cdf_distance(prob)
        n = numel(h);
        distance = max([max((1:n)'/n-prob),max(prob-(0:n-1)'/n)]);
    end
end
