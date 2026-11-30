function [v,pdf,q]=u3_region_proposal(p,sphere,inversePhase,position,incident,id,u)
% 在平面内分块引导采样。曲线连接的接收判据由调用方执行。
prob=[.15,.15,.25,.45];
edges=[0,.003,.008,p.window_m/2];
category=discretize(u(:,1),[0,cumsum(prob(1:end-1)),1]);
v=zeros(numel(id),3);
pick=category==1;
v(pick,:)=ds_rotate(incident(id(pick),:),inversePhase(u(pick,2)),2*pi*u(pick,3));
for k=1:3
    pick=category==k+1;
    xy=square_ring(edges(k),edges(k+1),u(pick,2),u(pick,3));
    ray=[xy-position(id(pick),1:2),p.distance_m-position(id(pick),3)];
    v(pick,:)=ray./vecnorm(ray,2,2);
end

mu=min(1,max(-1,sum(v.*incident(id,:),2)));
index=discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
native=diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
pdf=native(index);
q=prob(1)*pdf;
forward=find(v(:,3)>0);
z=p.distance_m-position(id(forward),3);
l=z./v(forward,3);
xy=position(id(forward),1:2)+l.*v(forward,1:2);
region=discretize(max(abs(xy),[],2),edges);
use=~isnan(region);
region=region(use);
area=4*diff(edges.^2);
pick=forward(use);
solidAngleDensity=reshape(prob(region+1)./area(region),[],1).*(l(use).^2./v(pick,3));
q(pick)=q(pick)+solidAngleDensity;
assert(all(q>0 & isfinite(q)),'分区方向提议必须具有正的完整密度。');
end

function xy=square_ring(inner,outer,u,v)
if inner==0
    xy=outer*([u,v]*2-1);
    return
end
% 不重叠的左、右、下、上矩形，各自概率与面积成正比。
bounds=[-outer,-inner,-outer,outer;inner,outer,-outer,outer; ...
        -inner,inner,-outer,-inner;-inner,inner,inner,outer];
area=(bounds(:,2)-bounds(:,1)).*(bounds(:,4)-bounds(:,3));
threshold=[0;cumsum(area)/sum(area)];
threshold(end)=1;
k=discretize(u,threshold);
p=reshape(threshold(k),[],1);
r=(u-p)./(reshape(threshold(k+1),[],1)-p);
xy=[bounds(k,1)+r.*(bounds(k,2)-bounds(k,1)), ...
    bounds(k,3)+v.*(bounds(k,4)-bounds(k,3))];
end
