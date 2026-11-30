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

function [v,pdf,qmix,valueNorm] = r3_multiple(sphere,inversePhase,position,incident,random,p)
m=size(position,1); K=size(random,2); assert(K==8,'K 必须为 8。');
wts=[1 2 2 1 2]/8; L=p.distance_m; half=p.window_m/2; ring=0.008;
A=[36e-6,220e-6,320e-6];
cube=zeros(m,K,3);
for s=1:K
    u=random(:,s,:);
    comp=discretize(u(:,1),[0,cumsum(wts(1:end-1)),1]);
    for h=1:5
        idx=find(comp==h);
        if isempty(idx), continue; end
        uu=u(idx,:);
        switch h
            case 1
                z=2*uu(:,2)-1; phi=2*pi*uu(:,3); r=sqrt(1-z.^2);
                vv=[r.*cos(phi),r.*sin(phi),z];
            case 2
                vv=ds_rotate(incident(idx,:),inversePhase(uu(:,2)),2*pi*uu(:,3));
            case 3
                tx=-0.003+0.006*uu(:,2); ty=-0.003+0.006*uu(:,3);
                vv=[tx-position(idx,1),ty-position(idx,2),L-position(idx,3)];
                vv=vv./sqrt(sum(vv.^2,2));
            case 4
                vv=r3_area_dir(position(idx,:),uu,L,half,ring,2);
            case 5
                vv=r3_area_dir(position(idx,:),uu,L,half,ring,3);
        end
        cube(idx,s,:)=reshape(vv,numel(idx),1,3);
    end
end
v=reshape(cube,m*K,3);
pos=repmat(position,K,1); inc=repmat(incident,K,1);
pdfv=r3_phase_pdf(inc,v,sphere);
q0=ones(m*K,1)/(4*pi); qmie=pdfv;
q1=r3_qarea(pos,v,L,A(1),'center'); q2=r3_qarea(pos,v,L,A(2),'mid'); q3=r3_qarea(pos,v,L,A(3),'outer');
qmix=wts(1)*q0+wts(2)*qmie+wts(3)*q1+wts(4)*q2+wts(5)*q3;
qmix=max(qmix,1e-300); pdf=pdfv; valueNorm=ones(m*K,1);
end

function q = r3_qarea(pos,v,L,A,region)
d=L-pos(:,3); vz=v(:,3); q=zeros(size(pos,1),1); ok=d>0 & vz>0;
if ~any(ok), return; end
u=pos(ok,1:2)+d(ok).*v(ok,1:2)./vz(ok); mm=max(abs(u),[],2);
switch region
    case 'center', inside=mm<=0.003;
    case 'mid', inside=mm>0.003 & mm<=0.008;
    otherwise, inside=mm>0.008 & mm<=0.012;
end
idx=find(ok); q(idx(inside))=d(idx(inside)).^2./(A*vz(idx(inside)).^3);
end

function v = r3_area_dir(position,uu,L,half,ring,region)
m=size(position,1); d=L-position(:,3); v=zeros(m,3);
if region==2
    inner=0.003; w=inner-ring; s=uu(:,1); tx=zeros(m,1); ty=zeros(m,1);
    i1=s<80/220; i2=s>=80/220 & s<160/220; i3=s>=160/220 & s<190/220; i4=s>=190/220;
    tx(i1)=-inner+w*uu(i1,2); ty(i1)=-inner+0.016*uu(i1,3);
    tx(i2)=ring+w*uu(i2,2); ty(i2)=-inner+0.016*uu(i2,3);
    tx(i3)=-ring+0.006*uu(i3,2); ty(i3)=ring+w*uu(i3,3);
    tx(i4)=-ring+0.006*uu(i4,2); ty(i4)=-inner+w*uu(i4,3);
else
    inner=ring; w=half-inner; s=uu(:,1); tx=zeros(m,1); ty=zeros(m,1);
    i1=s<0.3; i2=s>=0.3 & s<0.6; i3=s>=0.6 & s<0.8; i4=s>=0.8;
    tx(i1)=-half+w*uu(i1,2); ty(i1)=-half+0.024*uu(i1,3);
    tx(i2)=ring+w*uu(i2,2); ty(i2)=-half+0.024*uu(i2,3);
    tx(i3)=-ring+0.016*uu(i3,2); ty(i3)=ring+w*uu(i3,3);
    tx(i4)=-ring+0.016*uu(i4,2); ty(i4)=-half+w*uu(i4,3);
end
v=[tx-position(:,1),ty-position(:,2),d]; v=v./sqrt(sum(v.^2,2));
end

function pdf = r3_phase_pdf(inc,v,sphere)
mu=min(1,max(-1,sum(v.*inc,2)));
j=discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
pp=diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu)); pdf=pp(j);
end
