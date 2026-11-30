function [pos,dir,arc,status,peak] = s3_advance(pos,dir,budget,L,medium)
peak = max(abs(pos(:,1:2)),[],2);
if isempty(medium)
    [zHit,side] = slab_exit(pos,dir,L);
    arc = min(zHit,budget);
    pos = pos+arc.*dir;
    status = side.*(zHit<=budget);
    pos(status==1,3)=L;
    pos(status==2,3)=0;
    peak=max(peak,max(abs(pos(:,1:2)),[],2));
    return
end

% 水体支撑区外是均匀水。路径可离开并重新进入支撑区。
tol = 2e-11;
arc = zeros(size(budget));
status = zeros(size(budget));
ids = (1:numel(budget)).';
for iter = 1:30000
    if isempty(ids), return; end
    x = pos(ids,:);
    d = dir(ids,:);
    left = budget(ids)-arc(ids);
    [zHit,~] = slab_exit(x,d,L);
    [entry,exit] = transverse_box(x(:,1:2),d(:,1:2),medium.half);
    inside = entry<=tol & exit>tol;
    h = min(left,zHit);
    outside = ~inside & exit>entry+tol;
    h(outside) = min(h(outside),entry(outside));
    h(inside) = min(h(inside),min(medium.hmax,0.65*medium.dx./max(abs(d(inside,1:2)),[],2)));
    assert(all(isfinite(h) & h>=0),'曲线步长无效。');
    nextX = x+h.*d;
    nextD = d;
    if any(inside)
        q = find(inside);
        [nextX(q,:),nextD(q,:)] = midpoint(x(q,:),d(q,:),h(q),medium);
        crossed = nextX(q,3)>L+tol | nextX(q,3)<-tol;
        q = q(crossed);
        if ~isempty(q)
            % 用同一步进器定位最先到达的物理出口。
            front = nextX(q,3)>L;
            lo = zeros(numel(q),1);
            hi = h(q);
            for j = 1:26
                mid = (lo+hi)/2;
                posMid = midpoint(x(q,:),d(q,:),mid,medium);
                pass = (front & posMid(:,3)>=L) | (~front & posMid(:,3)<=0);
                hi(pass)=mid(pass);
                lo(~pass)=mid(~pass);
            end
            h(q)=hi;
            [nextX(q,:),nextD(q,:)] = midpoint(x(q,:),d(q,:),h(q),medium);
        end
    end
    arc(ids)=arc(ids)+h;
    endFront = nextX(:,3)>=L-tol & nextD(:,3)>0;
    endBack = nextX(:,3)<=tol & nextD(:,3)<0;
    nextX(endFront,3)=L;
    nextX(endBack,3)=0;
    pos(ids,:)=nextX;
    dir(ids,:)=nextD;
    peak(ids)=max(peak(ids),max(abs(nextX(:,1:2)),[],2));
    status(ids(endFront))=1;
    status(ids(endBack))=2;
    done = endFront | endBack | budget(ids)-arc(ids)<=tol;
    ids=ids(~done);
end
error('UWLD:DynamicScatterStepLimit','到达曲线射线步数上限。');
end

function [d,side] = slab_exit(pos,dir,L)
forward = dir(:,3)>0;
backward = dir(:,3)<0;
d = inf(size(forward));
d(forward) = (L-pos(forward,3))./dir(forward,3);
d(backward) = -pos(backward,3)./dir(backward,3);
d = max(d,0);
side = double(forward)+2*double(backward);
end

function [entry,leave] = transverse_box(pos,dir,half)
stationary = dir==0;
slope = dir;
slope(stationary)=1;
lo = (-half-pos)./slope;
hi = (half-pos)./slope;
left = min(lo,hi);
right = max(lo,hi);
left(stationary)=-inf;
right(stationary)=inf;
right(stationary & abs(pos)>=half)=-inf;
entry = max(0,max(left,[],2));
leave = min(right,[],2);
end

function [xNew,dNew] = midpoint(x,d,h,m)
a = acceleration(x,d,m);
dHalf = unit(d+(h/2).*a);
aHalf = acceleration(x+(h/2).*d,dHalf,m);
xNew = x+h.*dHalf;
dNew = unit(d+h.*aHalf);
end

function a = acceleration(x,d,m)
inside = all(abs(x(:,1:2))<m.half,2) & x(:,3)>0 & x(:,3)<m.L;
a = zeros(size(x));
q = x(inside,:);
u = d(inside,:);
if isempty(q), return; end

% 周期节点上的双线性插值。横窗及其导数把代理场接到均匀外区。
xy = (q(:,1:2)+m.grid_half)/m.dx;
ij = floor(xy);
frac = xy-ij;
k = min(floor(q(:,3)/m.dz)+1,size(m.projected,3));
axial = min(1,max(0,q(:,3)/m.dz-k+1));
i0 = mod(ij(:,1),m.n);
j0 = mod(ij(:,2),m.n);
i1 = mod(i0+1,m.n);
j1 = mod(j0+1,m.n);
layer = (k-1)*m.n^2;
v00 = double(m.projected(1+j0+i0*m.n+layer));
v10 = double(m.projected(1+j0+i1*m.n+layer));
v01 = double(m.projected(1+j1+i0*m.n+layer));
v11 = double(m.projected(1+j1+i1*m.n+layer));
fx=frac(:,1);
fy=frac(:,2);
v0=v00+fx.*(v10-v00);
v1=v01+fx.*(v11-v01);
v=v0+fy.*(v1-v0);
vx=((1-fy).*(v10-v00)+fy.*(v11-v01))/m.dx;
vy=(v1-v0)/m.dx;

z = axial;
switch m.profile
    case 1
        g = 30*z.^2.*(1-z).^2/m.dz;
        gz = 60*z.*(1-z).*(1-2*z)/m.dz^2;
    case 2
        g = 140*z.^3.*(1-z).^3/m.dz;
        gz = 420*z.^2.*(1-z).^2.*(1-2*z)/m.dz^2;
    case 3
        g = 60*z.^3.*(1-z).^2/m.dz;
        gz = 60*z.^2.*(1-z).*(3-5*z)/m.dz^2;
end
t = min(1,max((abs(q(:,1:2))-m.core)/(m.half-m.core),0));
taper = (1-t).^2.*(1+2*t);
dtaper = -6*t.*(1-t).*sign(q(:,1:2))/(m.half-m.core);
w = prod(taper,2);
gradient = [g.*(w.*vx+dtaper(:,1).*taper(:,2).*v), ...
    g.*(w.*vy+dtaper(:,2).*taper(:,1).*v),gz.*w.*v];
a(inside,:) = (gradient-u.*sum(u.*gradient,2))./(m.n0+g.*w.*v);
end


function u = unit(u)
u = u./sqrt(sum(u.^2,2));
end
