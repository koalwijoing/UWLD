function r = r3_trace(p,phase,seed,stepsPerLayer,paired,options)
% 保存每个父光子包的接收得分。phase 为 uwld_wave 输出的单时刻逐层相位。
% paired=true 将随机数锁定到父包编号和散射阶次，跨场景用相同随机数。
arguments
    p
    phase
    seed
    stepsPerLayer
    paired
    options.time_s (1,1) double = 0
    options.method (1,1) string {mustBeMember(options.method,["analog","stratified","hybrid"])} = "analog"
    options.cone_directions (1,1) double {mustBeInteger,mustBePositive} = 8
    options.medium = []
    options.proposal (1,1) string {mustBeMember(options.proposal,["legacy","region"])} = "legacy"
    options.detail (1,1) logical = true
    options.angular_design (1,1) string {mustBeMember(options.angular_design,["iid","product"])} = "iid"
    options.terminal_depth_m (1,1) double {mustBePositive} = .15
    options.outer_mix (1,1) double = 0
    options.outer_half_m (1,1) double = .008
    options.terminal_proposal (1,1) string {mustBeMember(options.terminal_proposal,["legacy","stratified"])} = "legacy"
end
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
pointing = uwld_source_pointing(p,options.time_s);
pos(:,1:2) = pos(:,1:2)+pointing(1:2);
dir(:,1:2) = dir(:,1:2)+tan(pointing(3:4));
dir = unit(dir);
path = zeros(N,1);
indexPath=zeros(N,1);
packet=p.input_w/N;
parts={};
vertices={};
order = zeros(N,1);
status = zeros(N,1);
peakXY = max(abs(pos(:,1:2)),[],2);
ids = (1:N).';
medium = options.medium;
if isempty(medium) && ~isempty(phase)
    medium=ds_medium(p,phase,stepsPerLayer);
    medium.grid_half=medium.half;
    medium.profile=1;
end

thresholds=[.008,.012,.024,.048];
conditionalExposure=zeros(3,numel(thresholds));
weightedLaunch = ones(N,1);
iw = ones(N,1);
terminal = false(N,1);
conditional = zeros(N,6);
firstFlight=nan(N,1);
firstStratum=zeros(N,1,'uint8');
lastCollision=nan(N,3);
% 每父包分别保存六个接收域中最大的单候选贡献及其碰撞参数。
strongest=zeros(N,6,8);
conditionalMap = zeros(n);
radii = [p.main_radius_m,p.comparison_radius_m];
neeRng = stream(seed,4);
outerRng = stream(seed,5);
first = true;
scatterRound = 0;
absorbedW = 0;
while ~isempty(ids)
    scatterRound = scatterRound+1;
    if b>0
        u = uniform(pathRng,N,ids,paired);
        if first && options.method~="analog"
            [flight,weightedLaunch,strata] = ds_first_flight(u,b,L);
            firstStratum=uint8(strata);
        else
            flight = -log1p(-u)/b;
        end
    else
        flight = inf(size(ids));
    end
    if first, firstFlight=flight; end
    [pos(ids,:),dir(ids,:),ds,code,peak,dn] = p6_advance(pos(ids,:),dir(ids,:),flight,L,medium);
    if p.absorption>0
        Win = packet*weightedLaunch(ids).*iw(ids).*exp(-p.absorption*path(ids));
        absorbedW = absorbedW + sum(Win.*(1-exp(-p.absorption*ds)));
    end
    path(ids) = path(ids)+ds;
    indexPath(ids)=indexPath(ids)+dn;
    peakXY(ids) = max(peakXY(ids),peak);
    status(ids) = code;
    ids = ids(code==0);
    if isempty(ids), break; end
    lastCollision(ids,:)=pos(ids,:);
    vertices{end+1}=[ids,order(ids)+1,pos(ids,:),dir(ids,:),path(ids),indexPath(ids)]; %#ok<AGROW>
    assert(all(order(ids)<9999),'散射阶次超过上限。');
    if options.method=="hybrid"
        terminal(ids) = pos(ids,3)>=L-options.terminal_depth_m;
        use = ids(terminal(ids));
        if ~isempty(use)
            incoming = weightedLaunch(use).*iw(use).*exp(-p.absorption*path(use));
            neeRng.Substream = 3+scatterRound;
            if paired
                random=rand(neeRng,N,options.cone_directions,3);
                random=random(use,:,:);
            else
                random=rand(neeRng,numel(use),options.cone_directions,3);
            end
            if options.angular_design=="product"
                assert(options.cone_directions==32,'角度分层使用 4×8 格。');
                index=0:31;
                random(:,:,2)=(random(:,:,2)+mod(index,4))/4;
                random(:,:,3)=(random(:,:,3)+floor(index/4))/8;
            end
            [scores,addedMap,exposure,top,E] = r3_conditional(p,medium,sphere,inversePhase, ...
                pos(use,:),dir(use,:),incoming,random,radii,peakXY(use),thresholds,"multiple",options.detail);
            ep=use(E.source_local);
            parts{end+1}=assemble_events(ep,order(ep)+1,2,E.slot,E.xyz_m,E.exit_dir,E.last_dir, ...
                path(ep),E.leg_m,indexPath(ep),E.leg_dn_m,packet*E.weight_fraction,E.window,E.aperture); %#ok<AGROW>
            if options.detail
                top(:,:,8)=repmat(order(use)+1,1,6);
                update=top(:,:,1)>strongest(use,:,1);
                selected=strongest(use,:,:);
                newRows=repmat(update,1,1,8);
                selected(newRows)=top(newRows);
                strongest(use,:,:)=selected;
            end
            conditionalExposure=conditionalExposure+exposure;
            conditional(use,:) = conditional(use,:)+scores;
            conditionalMap = conditionalMap+addedMap;
        end
    end
    first = false;
    u1 = uniform(angleRng,N,ids,paired);
    u2 = uniform(angleRng,N,ids,paired);
    dirPhase = ds_rotate(dir(ids,:),inversePhase(u1),2*pi*u2);
    if options.outer_mix > 0 && b > 0
        rr = rand(outerRng,N,3); rr = rr(ids,:);
        [vT,validT] = r3_outer_target(pos(ids,:),rr,p.distance_m,p.window_m/2,options.outer_half_m);
        inc = dir(ids,:);
        pdfP = r2_phase_pdf(inc,dirPhase,sphere);
        pick = rand(outerRng,N,1); pick = pick(ids,:) < options.outer_mix;
        useT = pick & validT;
        v = dirPhase; v(useT,:) = vT(useT,:);
        pdfV = r2_phase_pdf(inc,v,sphere);
        geom = struct('L_m',p.distance_m,'half_m',p.window_m/2,'ring_m',options.outer_half_m,'area_m2',4*((p.window_m/2)^2-options.outer_half_m^2));
        qo = qOuter(pos(ids,:),v,geom);
        beta_eff = options.outer_mix.*double(validT);
        q = (1-beta_eff).*pdfV + beta_eff.*qo;
        q = max(q,1e-300);
        iw(ids) = iw(ids).*pdfV./q;
        dir(ids,:) = v;
    else
        dir(ids,:) = dirPhase;
    end
    order(ids) = order(ids)+1;
end

weight = packet*weightedLaunch.*exp(-p.absorption*path).*iw;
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
xyMax=max(abs(pos(:,1:2)),[],2);
receive = fov & [inWindow,inCircle,xyMax<=.003,xyMax>.003 & xyMax<=.008,xyMax>.008 & inWindow];
actual = weight.*(receive & scattered);
score = packet*conditional+actual.*~terminal;
direct = weight.*(receive & ~scattered);
keep = actual(:,1)>0 & ~terminal;
sel=find(any(actual(:,1:3)>0,2) & ~terminal);
missing=nan(numel(sel),1);
parts{end+1}=assemble_events(sel,order(sel),1,zeros(numel(sel),1),pos(sel,:),dir(sel,:), ...
    nan(numel(sel),3),missing,missing,missing,missing,weight(sel),receive(sel,1),receive(sel,2:3));
parts{end}(:,16:17)=[path(sel),indexPath(sel)];  % whole path for the ordinary branch
events=vertcat(parts{:});
if isempty(vertices)
    history=zeros(0,10);
else
    history=vertcat(vertices{:});
    last=accumarray(events(:,1),events(:,2),[N,1],@max,0);
    history=history(history(:,2)<=last(history(:,1)),:);
end
dx = p.window_m/n;
ix = min(n,floor((pos(keep,1)+half)/dx)+1);
iy = min(n,floor((pos(keep,2)+half)/dx)+1);
map = accumarray([iy,ix],weight(keep),[n,n])+packet*conditionalMap;
absorbed = absorbedW;
forward = sum(weight(front));
backward = sum(weight(back));
launched = packet*sum(weightedLaunch);
exposure=packet*conditionalExposure+(actual(:,1:3).*~terminal).'*double(peakXY>=thresholds);
strongest(:,:,1)=packet*strongest(:,:,1);
r = struct('events',events,'collision_history',history,'first_flight_m',firstFlight,'first_stratum',firstStratum,'last_collision_m',lastCollision, ...
    'strongest_conditional',strongest,'score_w',score, ...
    'analog_score_w',actual.*~terminal,'path_excursion_threshold_m',thresholds, ...
    'path_excursion_scattered_w',exposure,'analog_hits',sum(actual>0,1),'conditional_score_w',packet*conditional, ...
    'realized_input_w',launched,'launch_weight',weightedLaunch, ...
    'is_terminal_last_collision',terminal,'direct_w',sum(direct,1),'map_w',map, ...
    'conditional_map_w',packet*conditionalMap, ...
    'position_m',pos,'direction',dir,'length_m',path,'order',order,'status',status, ...
    'peak_xy_m',peakXY,'excess_delay_s',max(path-L,0)*p.water_index/299792458, ...
    'absorbed_w',absorbed,'forward_w',forward,'backward_w',backward, ...
    'closure_rel',(absorbed+forward+backward)/launched-1);
assert(abs(sum(map,'all')-sum(score(:,1)))<=1e-14*p.input_w,'整窗分箱与父包功率不一致。');
end

function evt=assemble_events(parent,order,type,slot,xyz,direction,legDirection,prefix,leg,prefixDn,legDn,power,window,disk)
evt=[parent,order,repmat(type,numel(parent),1),slot,xyz,direction,legDirection,prefix,leg, ...
    prefix+leg,prefixDn+legDn,power,double(window),double(disk),prefixDn,legDn];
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

function u = unit(u)
u = u./sqrt(sum(u.^2,2));
end

function [v,q,valid] = r2_outer_target(pos,rr,L,half,ring)
% 在接收面外环均匀取目标点，返回方向、提议密度与有效性。
m = size(pos,1);
v = zeros(m,3); q = zeros(m,1); valid = false(m,1);
if ring >= half || ring <= 0, return; end
w = half - ring;
A = 4*(half^2 - ring^2);
if A <= 0, return; end
z0 = L - pos(:,3);
p1 = 0.3; p2 = 0.6; p3 = 0.8;
s = rr(:,1);
tx = zeros(m,1); ty = zeros(m,1);
i1 = s < p1; i2 = s >= p1 & s < p2; i3 = s >= p2 & s < p3; i4 = s >= p3;
tx(i1) = -half + rr(i1,2)*w; ty(i1) = -half + rr(i1,3)*2*half;
tx(i2) = ring + rr(i2,2)*w; ty(i2) = -half + rr(i2,3)*2*half;
tx(i3) = -ring + rr(i3,2)*2*ring; ty(i3) = ring + rr(i3,3)*w;
tx(i4) = -ring + rr(i4,2)*2*ring; ty(i4) = -half + rr(i4,3)*w;
v = [tx-pos(:,1),ty-pos(:,2),z0];
r = vecnorm(v,2,2);
valid = z0 > 0 & r > 0;
v(valid,:) = v(valid,:)./r(valid);
q(valid) = r(valid).^3./(A*z0(valid));
end

function pdf = r2_phase_pdf(inc,v,sphere)
mu = min(1,max(-1,sum(v.*inc,2)));
j = discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
p = diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
pdf = p(j);
end


function [v,valid] = r3_outer_target(position,rr,L,half,ring)
% 外方环目标点：条带概率按面积计算，返回方向与有效性。
m=size(position,1); v=zeros(m,3); valid=false(m,1);
if ring<=0 || ring>=half, return; end
d=L-position(:,3); A=4*(half^2-ring^2); pL=2*half*(half-ring)/A; pR=pL; pB=2*ring*(half-ring)/A; pT=pB;
cum=[pL,pL+pR,pL+pR+pB,1]; s=rr(:,1); tx=zeros(m,1); ty=zeros(m,1);
i1=s<cum(1); i2=s>=cum(1)&s<cum(2); i3=s>=cum(2)&s<cum(3); i4=s>=cum(3);
tx(i1)=-half+(half-ring)*rr(i1,2); ty(i1)=-half+2*half*rr(i1,3);
tx(i2)= ring+(half-ring)*rr(i2,2); ty(i2)=-half+2*half*rr(i2,3);
ty(i3)=-half+(half-ring)*rr(i3,2); tx(i3)=-ring+2*ring*rr(i3,3);
ty(i4)= ring+(half-ring)*rr(i4,2); tx(i4)=-ring+2*ring*rr(i4,3);
v=[tx-position(:,1),ty-position(:,2),d];
r=sqrt(sum(v.^2,2)); valid=d>0 & r>0;
v(valid,:)=v(valid,:)./r(valid);
end
