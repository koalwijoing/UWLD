function [s,weight,layer,P] = first_flight_strata(d,b,L,u,Q)
% d 是初始方向到接收面的真实沿程距离。u 是 [0,1) 的均匀变量。
cuts=d.*([0,L-.10,L-.01,L]/L);
start=cuts(:,1:3);
width=diff(cuts,1,2);
conditionalMass=-expm1(-b*width);
P=[exp(-b*start).*conditionalMass,exp(-b*d)];
qThreshold=[0,cumsum(Q)];
qThreshold(end)=1;
layer=discretize(u,qThreshold);
i=sub2ind(size(P),(1:numel(d))',layer);
weight=P(i)./reshape(Q(layer),[],1);
s=d;
hits=layer<4;
k=sub2ind(size(start),find(hits),layer(hits));
qLeft=reshape(qThreshold(layer(hits)),[],1);
uWithin=(u(hits)-qLeft)./reshape(Q(layer(hits)),[],1);
s(hits)=start(k)-log1p(-uWithin.*conditionalMass(k))/b;
end
