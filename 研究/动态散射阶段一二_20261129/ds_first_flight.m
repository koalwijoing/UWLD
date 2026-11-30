function [length,ratio,stratum,Q,P,cuts] = ds_first_flight(u,b,L)
% 在沿路径弧长 s 上随机分层，返回目标分布 / 提议分布。
cuts=[0,L-.15,L-.02,L+.02,Inf];
assert(b>0 && L>.15 && all(u>=0 & u<1),'自由程分层参数超出试验范围。');
Q=[.70,.15,.10,.05];
threshold=[0,cumsum(Q)];
threshold(end)=1;
start=cuts(1:end-1);
mass=-expm1(-b*diff(cuts));
P=exp(-b*start).*mass;
stratum=discretize(u,threshold);
within=(u-reshape(threshold(stratum),[],1))./reshape(Q(stratum),[],1);
within=min(within,1-eps);
length=reshape(start(stratum),[],1)-log1p(-within.*reshape(mass(stratum),[],1))/b;
ratio=reshape(P(stratum)./Q(stratum),[],1);
end
