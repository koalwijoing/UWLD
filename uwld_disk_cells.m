function w = uwld_disk_cells(x,edges,dx,r,c)
% Exact fraction of each square occupied by the disk under a constant
% intra-pixel irradiance assumption. Compute the analytic primitive only
% for boundary pixels.
w = struct('index',[],'weight',[]);
tol = dx*1e-12;
if any(~isfinite(c)) || any(c-r<edges(1)-tol) || any(c+r>edges(end)+tol)
    return
end
ix = find(abs(x-c(1))<=r+dx/2);
iy = find(abs(x-c(2))<=r+dx/2);
xx = (x(ix)-c(1))/dx;
yy = (x(iy).'-c(2))/dx;
R = r/dx;
inside = (abs(xx)+.5).^2+(abs(yy)+.5).^2<=R^2;
cut = ~inside & (max(abs(xx)-.5,0).^2+max(abs(yy)-.5,0).^2<R^2);
[rows,cols] = find(cut);
weights = double(inside);
if ~isempty(rows)
    X = reshape(xx(cols),[],1);
    Y = reshape(yy(rows),[],1);
    a = corner(X+.5,Y+.5,R)-corner(X-.5,Y+.5,R) ...
        -corner(X+.5,Y-.5,R)+corner(X-.5,Y-.5,R);
    weights(cut) = min(1,max(0,a));
end
[i,j,v] = find(weights);
w.index = reshape(iy(i),[],1)+(reshape(ix(j),[],1)-1)*numel(x);
w.weight = v;
end

function f = corner(x,y,r)
% Oriented area of disk intersected with rectangle from origin to (x,y).
u = min(abs(x),r);
v = min(abs(y),r);
cut = min(u,sqrt(max(0,(r-v).*(r+v))));
f = sign(x).*sign(y).*(v.*cut+circle_primitive(u,r)-circle_primitive(cut,r));
end

function h = circle_primitive(x,r)
h = .5*(x.*sqrt(max(0,(r-x).*(r+x)))+r^2*asin(min(1,x/r)));
end
