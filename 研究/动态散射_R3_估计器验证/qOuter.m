function q = qOuter(position,v,geom)
% 纯函数：实际方向 v 的外围面积提议密度（sr^-1）。
% geom: L_m, half_m, ring_m, area_m2；position/v 为 n×3。
d = geom.L_m - position(:,3);
vz = v(:,3);
ok = d > 0 & vz > 0;
q = zeros(size(position,1),1);
if ~any(ok), return; end
u = position(ok,1:2) + d(ok).*v(ok,1:2)./vz(ok);
m = max(abs(u),[],2);
inside = m > geom.ring_m & m <= geom.half_m;
idx = find(ok);
q(idx(inside)) = d(idx(inside)).^2 ./ (geom.area_m2 .* vz(idx(inside)).^3);
end
