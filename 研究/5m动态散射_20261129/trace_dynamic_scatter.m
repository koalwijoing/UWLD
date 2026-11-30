function r = trace_dynamic_scatter(p,phase,seed,stepsPerLayer,paired)
% 保存每个父光子包的接收得分。phase 为 uwld_wave 输出的单时刻逐层相位。
% paired=true 将随机数锁定到父包编号和散射阶次，跨场景用相同随机数。
n = p.grid;
N = p.packets;
L = p.distance_m;
b = p.scattering*p.mie;
if b>0
    sphere = uwld_scatter_phase(p);
    assert(strcmp(sphere.model,'mie') && sphere.c_abs_m2==0 && p.bubble_fraction==0, ...
        '本轮只使用单粒径非吸收颗粒。');
    inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
end
startRng = stream(seed,1);
pathRng = stream(seed,2);
angleRng = stream(seed,3);
divergence = p.wavelength_m/(pi*p.water_index*p.waist_m);
pos = [randn(startRng,N,2)*(p.waist_m/2),zeros(N,1)];
dir = [randn(startRng,N,2)*(divergence/2),ones(N,1)];
pointing = uwld_source_pointing(p,0);
pos(:,1:2) = pos(:,1:2)+pointing(1:2);
dir(:,1:2) = dir(:,1:2)+tan(pointing(3:4));
dir = unit(dir);
path = zeros(N,1);
order = zeros(N,1);
status = zeros(N,1);
peakXY = max(abs(pos(:,1:2)),[],2);
ids = (1:N).';
if isempty(phase)
    medium = [];
else
    assert(isequal(size(phase),[n,n,p.layers]),'需要单帧完整相位屏。');
    medium = struct('half',p.window_m/2,'core',p.window_m/3,'dx',p.window_m/n, ...
        'n0',p.water_index,'dz',L/p.layers,'L',L,'n',n, ...
        'projected',phase.*(p.wavelength_m/(2*pi)), ...
        'hmax',L/p.layers/stepsPerLayer);
end
while ~isempty(ids)
    if b>0
        u = uniform(pathRng,N,ids,paired);
        flight = -log1p(-u)/b;
    else
        flight = inf(size(ids));
    end
    [pos(ids,:),dir(ids,:),ds,code,peak] = advance(pos(ids,:),dir(ids,:),flight,L,medium);
    path(ids) = path(ids)+ds;
    peakXY(ids) = max(peakXY(ids),peak);
    status(ids) = code;
    ids = ids(code==0);
    if isempty(ids), break; end
    assert(all(order(ids)<9999),'散射阶次超过上限。');
    cosine = inversePhase(uniform(angleRng,N,ids,paired));
    azimuth = 2*pi*uniform(angleRng,N,ids,paired);
    dir(ids,:) = rotate(dir(ids,:),cosine,azimuth);
    order(ids) = order(ids)+1;
end

packet = p.input_w/N;
weight = packet*exp(-p.absorption*path);
front = status==1;
back = status==2;
assert(all(front|back) && all(isfinite(path)) && all(path>=0),'光子未到达物理出口。');
fov = front & dir(:,3)>=cosd(p.fov_deg);
scattered = order>0;
half = p.window_m/2;
radii = [p.main_radius_m,p.comparison_radius_m];
assert(all(radii<=half),'接收圆孔超出记录窗口。');
inWindow = all(pos(:,1:2)>=-half & pos(:,1:2)<half,2);
inCircle = sum(pos(:,1:2).^2,2)<=radii.^2;
receive = fov & [inWindow,inCircle];
score = weight.*(receive & scattered);
direct = weight.*(receive & ~scattered);
keep = score(:,1)>0;
dx = p.window_m/n;
ix = min(n,floor((pos(keep,1)+half)/dx)+1);
iy = min(n,floor((pos(keep,2)+half)/dx)+1);
map = accumarray([iy,ix],weight(keep),[n,n]);
absorbed = packet*sum(-expm1(-p.absorption*path));
forward = sum(weight(front));
backward = sum(weight(back));
r = struct('score_w',score,'direct_w',sum(direct,1),'map_w',map, ...
    'position_m',pos,'direction',dir,'length_m',path,'order',order,'status',status, ...
    'peak_xy_m',peakXY,'excess_delay_s',max(path-L,0)*p.water_index/299792458, ...
    'absorbed_w',absorbed,'forward_w',forward,'backward_w',backward, ...
    'closure_rel',(absorbed+forward+backward)/p.input_w-1);
assert(abs(sum(map,'all')-sum(score(:,1)))<=1e-14*p.input_w,'整窗分箱与父包功率不一致。');
end

function [pos,dir,arc,status,peak] = advance(pos,dir,budget,L,medium)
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
    [zHit,side] = slab_exit(x,d,L);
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
xy = (q(:,1:2)+m.half)/m.dx;
ij = floor(xy);
frac = xy-ij;
k = min(floor(q(:,3)/m.dz)+1,size(m.projected,3));
axial = min(1,max(0,q(:,3)/m.dz-k+1));
i0 = mod(ij(:,1),m.n);
j0 = mod(ij(:,2),m.n);
i1 = mod(i0+1,m.n);
j1 = mod(j0+1,m.n);
layer = (k-1)*m.n^2;
v00 = m.projected(1+j0+i0*m.n+layer);
v10 = m.projected(1+j0+i1*m.n+layer);
v01 = m.projected(1+j1+i0*m.n+layer);
v11 = m.projected(1+j1+i1*m.n+layer);
fx=frac(:,1);
fy=frac(:,2);
v0=v00+fx.*(v10-v00);
v1=v01+fx.*(v11-v01);
v=v0+fy.*(v1-v0);
vx=((1-fy).*(v10-v00)+fy.*(v11-v01))/m.dx;
vy=(v1-v0)/m.dx;

z = axial;
g = 30*z.^2.*(1-z).^2/m.dz;
gz = 60*z.*(1-z).*(1-2*z)/m.dz^2;
t = max((abs(q(:,1:2))-m.core)/(m.half-m.core),0);
taper = (1-t).^2.*(1+2*t);
dtaper = -6*t.*(1-t).*sign(q(:,1:2))/(m.half-m.core);
w = prod(taper,2);
gradient = [g.*(w.*vx+dtaper(:,1).*taper(:,2).*v), ...
    g.*(w.*vy+dtaper(:,2).*taper(:,1).*v),gz.*w.*v];
a(inside,:) = (gradient-u.*sum(u.*gradient,2))./(m.n0+g.*w.*v);
end

function r=stream(seed,sub)
r=RandStream('mrg32k3a','Seed',seed);
r.Substream=sub;
end

function u = uniform(r,N,ids,paired)
if paired
    values = rand(r,N,1);
    u = values(ids);
else
    u = rand(r,numel(ids),1);
end
end

function out = rotate(u,mu,phi)
basis = [-u(:,2),u(:,1),zeros(size(u,1),1)];
near = abs(u(:,3))>0.9;
basis(near,:) = [zeros(nnz(near),1),-u(near,3),u(near,2)];
basis = unit(basis);
side = cross(u,basis,2);
out = unit(u.*mu+sqrt(max(0,(1-mu).*(1+mu))).*(basis.*cos(phi)+side.*sin(phi)));
end

function u = unit(u)
u = u./sqrt(sum(u.^2,2));
end
