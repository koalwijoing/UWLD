function r = u4_trace(p,phase,seed,stepsPerLayer,paired,options)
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
    options.backend (1,1) string {mustBeMember(options.backend,["matlab","mex"])} = "mex"
    options.proposal (1,1) string {mustBeMember(options.proposal,["legacy","region"])} = "legacy"
    options.detail (1,1) logical = true
    options.selective (1,1) double {mustBeMember(options.selective,[0,1,2])} = 0
    options.angular_design (1,1) string {mustBeMember(options.angular_design,["iid","product"])} = "iid"
    options.terminal_depth_m (1,1) double {mustBePositive} = .15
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
if ~isempty(medium), medium.use_mex=options.backend=="mex"; end
thresholds=[.008,.012,.024,.048];
conditionalExposure=zeros(3,numel(thresholds));
weightedLaunch = ones(N,1);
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
coinRng=stream(seed,7);
earlyRng=stream(seed,8);
selectedEarlyCollisions=0;
selectedLateCollisions=0;
first = true;
scatterRound = 0;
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
    [pos(ids,:),dir(ids,:),ds,code,peak] = u3_advance(pos(ids,:),dir(ids,:),flight,L,medium);
    path(ids) = path(ids)+ds;
    peakXY(ids) = max(peakXY(ids),peak);
    status(ids) = code;
    ids = ids(code==0);
    if isempty(ids), break; end
    lastCollision(ids,:)=pos(ids,:);
    assert(all(order(ids)<9999),'散射阶次超过上限。');
    if options.method=="hybrid"
        late=pos(ids,3)>=L-options.terminal_depth_m;
        early=false(size(ids));
        if options.selective>0
            remain=L-pos(ids,3);
            aim=[-pos(ids,1:2),remain];
            forwardAligned=sum(dir(ids,:).*aim,2)./vecnorm(aim,2,2) > cosd(13);
            if options.selective==1
                rho=(.12+.46*(remain<=1.8)).*(.45+.55*forwardAligned);
            else
                rho=(.28+.40*(remain<=2.5)).*(.55+.45*forwardAligned);
            end
            coinRng.Substream=7+scatterRound;
            coin=rand(coinRng,N,1);
            early=~late & coin(ids)<rho;
        end
        terminal(ids)=late|early;
        use=ids(late);
        selectedLateCollisions=selectedLateCollisions+numel(use);
        if ~isempty(use)
            incoming = weightedLaunch(use).*exp(-p.absorption*path(use));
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
            [scores,addedMap,exposure,top] = u3_conditional(p,medium,sphere,inversePhase, ...
                pos(use,:),dir(use,:),incoming,random,radii,peakXY(use),thresholds,options.proposal,options.detail);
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
        use=ids(early);
        if ~isempty(use)
            earlyRng.Substream=8+scatterRound;
            random=rand(earlyRng,N,2,3);
            incoming=weightedLaunch(use).*exp(-p.absorption*path(use));
            [scores,addedMap,exposure,top]=u3_conditional(p,medium,sphere,inversePhase, ...
                pos(use,:),dir(use,:),incoming,random(use,:,:),radii,peakXY(use),thresholds,"region",options.detail);
            if options.detail
                top(:,:,8)=repmat(order(use)+1,1,6);
                update=top(:,:,1)>strongest(use,:,1);
                selected=strongest(use,:,:);
                newRows=repmat(update,1,1,8);
                selected(newRows)=top(newRows);
                strongest(use,:,:)=selected;
            end
            conditional(use,:)=conditional(use,:)+scores;
            conditionalMap=conditionalMap+addedMap;
            conditionalExposure=conditionalExposure+exposure;
            selectedEarlyCollisions=selectedEarlyCollisions+numel(use);
        end
    end
    first = false;
    cosine = inversePhase(uniform(angleRng,N,ids,paired));
    azimuth = 2*pi*uniform(angleRng,N,ids,paired);
    dir(ids,:) = ds_rotate(dir(ids,:),cosine,azimuth);
    order(ids) = order(ids)+1;
end

packet = p.input_w/N;
weight = packet*weightedLaunch.*exp(-p.absorption*path);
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
dx = p.window_m/n;
ix = min(n,floor((pos(keep,1)+half)/dx)+1);
iy = min(n,floor((pos(keep,2)+half)/dx)+1);
map = accumarray([iy,ix],weight(keep),[n,n])+packet*conditionalMap;
absorbed = packet*sum(weightedLaunch.*(-expm1(-p.absorption*path)));
forward = sum(weight(front));
backward = sum(weight(back));
launched = packet*sum(weightedLaunch);
exposure=packet*conditionalExposure+(actual(:,1:3).*~terminal).'*double(peakXY>=thresholds);
strongest(:,:,1)=packet*strongest(:,:,1);
r = struct('selected_early_collisions',selectedEarlyCollisions,'selected_late_collisions',selectedLateCollisions, ...
    'first_flight_m',firstFlight,'first_stratum',firstStratum,'last_collision_m',lastCollision, ...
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
