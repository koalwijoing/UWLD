function out = ds_rotate(u,mu,phi)
basis = [-u(:,2),u(:,1),zeros(size(u,1),1)];
near = abs(u(:,3))>0.9;
basis(near,:) = [zeros(nnz(near),1),-u(near,3),u(near,2)];
basis = basis./sqrt(sum(basis.^2,2));
side = cross(u,basis,2);
out = u.*mu+sqrt(max(0,(1-mu).*(1+mu))).*(basis.*cos(phi)+side.*sin(phi));
out = out./sqrt(sum(out.^2,2));
end
