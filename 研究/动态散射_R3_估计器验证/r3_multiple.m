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
        if h>=3
            cprev=sum(wts(1:h-1)); uu(:,1)=(uu(:,1)-cprev)/wts(h);
        end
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
                vv=r3_area_dir(position(idx,:),uu,L,2);
            case 5
                vv=r3_area_dir(position(idx,:),uu,L,3);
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
