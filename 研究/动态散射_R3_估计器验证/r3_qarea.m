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
