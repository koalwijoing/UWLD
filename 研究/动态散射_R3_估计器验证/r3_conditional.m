function [scores,map,exposure,top,events] = r3_conditional(p,medium,sphere,inversePhase,position,incident,w,random,radii,peakPrefix,thresholds,proposalMode,detail)
% 由末端碰撞积分下一段没有散射且实际落入接收域的贡献。
m=size(position,1);
K=size(random,2);
id=repmat((1:m).',K,1);
u=reshape(random,[],3);
half=p.window_m/2;
valueNorm=ones(size(id));
if proposalMode=="legacy"
    target=[-position(:,1:2),p.distance_m-position(:,3)];
    dist=vecnorm(target,2,2);
    axis=target./dist;
    delta=2*ones(m,3);
    coneR=[sqrt(2)*half,radii];
    outside=dist>coneR;
    frac=min(1,(coneR./dist).^2);
    delta(outside)=frac(outside)./(1+sqrt(1-frac(outside)));
    mix=[.20,.36,.36,.08]; % 相函数、方窗包围球、3 mm 球、0.55 mm 球
    z=discretize(u(:,1),[0,cumsum(mix(1:end-1)),1]);
    v=zeros(numel(id),3);
    raw=(z==1);
    v(raw,:)=ds_rotate(incident(id(raw),:),inversePhase(u(raw,2)),2*pi*u(raw,3));
    for k=1:3
        use=z==k+1;
        cap=delta(id(use),k);
        v(use,:)=ds_rotate(axis(id(use),:),1-cap.*u(use,2),2*pi*u(use,3));
    end

    % 使用与逆 CDF 线性插值完全相同的分段边界和方向密度。
    mu=min(1,max(-1,sum(v.*incident(id,:),2)));
    j=discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
    pdf=diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
    pdf=pdf(j);
    threshold=1-delta(id,:);
    inside=sum(v.*axis(id,:),2)>=threshold | delta(id,:)==2;
    proposal=mix(1)*pdf+sum(mix(2:4).*inside./(2*pi*delta(id,:)),2);
    assert(all(proposal>0),'条件估计的采样方向需要正的提议密度。');

elseif proposalMode=="multiple"
    [v,pdf,proposal,valueNorm]=r3_multiple(sphere,inversePhase,position,incident,random,p);
else
    [v,pdf,proposal]=u3_region_proposal(p,sphere,inversePhase,position,incident,id,u);
end
[endpos,outdir,len,code,peak,dn] = p6_advance(position(id,:),v,Inf(size(id)),p.distance_m,medium);
valid=code==1 & outdir(:,3)>=cosd(p.fov_deg);
circle=sum(endpos(:,1:2).^2,2)<=radii.^2;
window=all(endpos(:,1:2)>=-half & endpos(:,1:2)<half,2);
value=w(id).*pdf./proposal.*exp(-(p.absorption+p.scattering)*len)/K.*valueNorm(:);
xyMax=max(abs(endpos(:,1:2)),[],2);
take=valid & [window,circle,xyMax<=.003,xyMax>.003 & xyMax<=.008,xyMax>.008 & window];
scores=zeros(m,6);
top=zeros(m,6,8);
for k=1:6
    use=find(take(:,k));
    scores(:,k)=accumarray(id(use),value(use),[m 1]);
    if detail && ~isempty(use)
        maxima=accumarray(id(use),value(use),[m 1],@max,0);
        best=use(value(use)==maxima(id(use)));
        [parents,ix]=unique(id(best),'stable');
        best=best(ix);
        top(parents,k,1)=value(best);
        top(parents,k,2)=pdf(best);
        top(parents,k,3)=proposal(best);
        top(parents,k,4)=len(best);
        top(parents,k,5:7)=reshape(position(parents,:),[],1,3);
    end
end
exposure=(value.*take(:,1:3)).'*double(max(peak,peakPrefix(id))>=thresholds);
event=valid & any(take(:,1:3),2) & value>0;
events=struct('source_local',id(event),'slot',floor((find(event)-1)/m)+1, ...
    'xyz_m',endpos(event,:),'exit_dir',outdir(event,:),'last_dir',v(event,:), ...
    'leg_m',len(event),'leg_dn_m',dn(event),'weight_fraction',value(event), ...
    'window',take(event,1),'aperture',take(event,2:3));
keep=take(:,1);
n=p.grid;
dx=p.window_m/n;
ix=min(n,floor((endpos(keep,1)+half)/dx)+1);
iy=min(n,floor((endpos(keep,2)+half)/dx)+1);
map=accumarray([iy,ix],value(keep),[n n]);
end
