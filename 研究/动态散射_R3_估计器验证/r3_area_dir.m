function v = r3_area_dir(position,uu,L,region)
% 方环内均匀取点：左/右条带覆盖 y∈[-h,h]，下/上条带覆盖 x∈[-r,r]。
% uu(:,1) 已是分支内 [0,1) 局部随机数。
m=size(position,1); d=L-position(:,3);
if region==2, r=0.003; h=0.008; else, r=0.008; h=0.012; end
A=4*(h^2-r^2); pL=2*h*(h-r)/A; pR=pL; pB=2*r*(h-r)/A; pT=pB;
cum=[pL,pL+pR,pL+pR+pB,1];
s=uu(:,1); tx=zeros(m,1); ty=zeros(m,1);
i1=s<cum(1); i2=s>=cum(1)&s<cum(2); i3=s>=cum(2)&s<cum(3); i4=s>=cum(3);
tx(i1)=-h+(h-r)*uu(i1,2); ty(i1)=-h+2*h*uu(i1,3);
tx(i2)= r+(h-r)*uu(i2,2); ty(i2)=-h+2*h*uu(i2,3);
ty(i3)=-h+(h-r)*uu(i3,2); tx(i3)=-r+2*r*uu(i3,3);
ty(i4)= r+(h-r)*uu(i4,2); tx(i4)=-r+2*r*uu(i4,3);
v=[tx-position(:,1),ty-position(:,2),d];
v=v./sqrt(sum(v.^2,2));
end
