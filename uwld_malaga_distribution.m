function value = uwld_malaga_distribution(h,alpha,beta,coherent,quantity)
% 单位均值 Málaga。整数 beta 时，小尺度功率是有限 Gamma 混合。
% Jurado-Navas 等，arXiv:1102.1915，式 (4)–(6) 与附录 A。
if nargin < 5, quantity = 'logpdf'; end
g = 1-coherent;
scale = g+coherent/beta;
if beta == 1 || coherent == 0
    shapes = 1;
    log_weights = 0;
elseif coherent == 1
    shapes = beta;
    log_weights = 0;
else
    j = 0:beta-1;
    shapes = j+1;
    log_weights = gammaln(beta)-gammaln(j+1)-gammaln(beta-j) ...
        + j*log((coherent/beta)/scale) + (beta-1-j)*log(g/scale);
end

original_size = size(h);
h = double(h(:));
valid = h>0 & isfinite(h);
sample = h(valid);
if strcmp(quantity,'cdf')
    % 在大尺度 Gamma 变量的对数坐标积分，涵盖左尾和窄分布。
    limits = log(gammaincinv([1e-12,1-1e-12],alpha)/alpha);
    t = linspace(limits(1),limits(2),1+max(256,ceil(diff(limits)/.035)))';
    density_log_x = exp(alpha*(log(alpha)+t-exp(t))-gammaln(alpha));
    cdf = zeros(size(sample));
    for first = 1:128:numel(sample)
        block = first:min(first+127,numel(sample));
        argument = exp(-t)*(sample(block)'/scale);
        conditional = zeros(size(argument));
        for j = 1:numel(shapes)
            conditional = conditional + exp(log_weights(j))*gammainc(argument,shapes(j));
        end
        cdf(block) = trapz(t,density_log_x.*conditional,1)';
    end
    value = zeros(size(h));
    value(valid) = min(1,max(0,cdf));
    value(h==Inf) = 1;
else
    z = 2*sqrt((alpha/scale)*sample);
    terms = zeros(numel(sample),numel(shapes));
    for j = 1:numel(shapes)
        k = shapes(j);
        order = abs(alpha-k);
        logK = log(besselk(order,z,1))-z;
        % 高阶、小自变量可能让 K 超过 double 范围。
        overflow = isinf(logK) & logK>0;
        if any(overflow)
            u = z(overflow);
            logK(overflow) = gammaln(order)-log(2)-order*log(u/2) ...
                + log1p(u.^2/(4*(1-order)));
        end
        half_shape = (alpha+k)/2;
        terms(:,j) = log_weights(j) + log(2) + half_shape*log(alpha/scale) ...
            - gammaln(alpha) - gammaln(k) + (half_shape-1)*log(sample) + logK;
    end
    peak = max(terms,[],2);
    value = -inf(size(h));
    index = find(valid);
    usable = isfinite(peak);
    value(index(usable)) = peak(usable)+log(sum(exp(terms(usable,:)-peak(usable)),2));
end
value(isnan(h)) = NaN;
value = reshape(value,original_size);
end
