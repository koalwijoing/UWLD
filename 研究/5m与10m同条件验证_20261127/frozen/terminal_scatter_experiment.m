function s = terminal_scatter_experiment(p, x, progress)
% 直线 Mie MC 圆孔评分与可选混合 NEE 空间评分。功率单位均为 W。
% 移植 simulation_gui/physics.py 的 score_mc、stage2_mie/mc_transport.py
% 及 stage4_nee/nee_mixture_estimator.py 的有限接收窗口估计器。
if nargin < 3
    progress = @(fraction,message) [];
end
n = p.grid;
dx = p.window_m/n;
if numel(x) ~= n || any(abs(diff(x)/dx-1) > 1e-10, 'all')
    error('UWLD:ScatterGrid', '散射分箱与波动分支的网格尺寸或像素间隔不一致。');
end
edges = linspace(-p.window_m/2,p.window_m/2,n+1);
centers = (edges(1:end-1)+edges(2:end))/2;
radii = p.main_radius_m;
if p.dual
    radii = [radii p.comparison_radius_m];
end
s = struct('map_w',zeros(n),'map_half_w',zeros(n/2), ...
    'map_se_w',zeros(n),'map_half_se_w',zeros(n/2), ...
    'relative_l2_se',0,'relative_half_l2_se',0, ...
    'edges_m',edges,'centers_m',centers,'aperture_w',zeros(size(radii)), ...
    'aperture_by_seed_w',zeros(0,numel(radii)),'window_by_seed_w',zeros(0,1), ...
    'seed_ids',zeros(0,1),'sphere',[],'ledger',[],'image_estimator','disabled');
if ~p.mie || p.scattering == 0
    return
end

sphere = uwld_mie_sphere(p);
sphere.number_density_m3 = p.scattering/sphere.c_sca_m2;
sphere.particle_absorption_m_inv = sphere.number_density_m3*sphere.c_abs_m2;
bound = 64*eps*max([p.absorption sphere.particle_absorption_m_inv realmin]);
if ~isfinite(sphere.number_density_m3) || p.absorption-sphere.particle_absorption_m_inv < -bound
    error('UWLD:ParticleAbsorption','总吸收须大于或等于颗粒吸收 %.6g m^-1。',sphere.particle_absorption_m_inv);
end
s.sphere = sphere;
s.seed_ids = p.mc_seed+(0:p.mc_count-1).';
s.aperture_by_seed_w = zeros(p.mc_count,numel(radii));
s.window_by_seed_w = zeros(p.mc_count,1);
s.image_estimator = 'analog_mc';
if p.nee
    s.image_estimator = 'mixed_nee_cone_phase_full_pdf';
end
inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
sumSq = zeros(n);
sumSqHalf = zeros(n/2);
ledgers = cell(p.mc_count,1);
diagnostics = cell(p.mc_count,1);
for k = 1:p.mc_count
    seed = s.seed_ids(k);
    report = @(f,msg) progress(((k-1)+f)/p.mc_count,sprintf('Mie 种子 %d · %s',seed,msg));
    report(0,'发射光子包');
    tick = tic;
    [map,circle,ledger,diag] = traceSeed(p,seed,edges,radii,sphere,inversePhase,report);
    diag.wall_s = toc(tick);
    diagnostics{k} = diag;
    half = sumPairs(map);
    d = map-s.map_w;
    s.map_w = s.map_w+d/k;
    sumSq = sumSq+d.*(map-s.map_w);
    d = half-s.map_half_w;
    s.map_half_w = s.map_half_w+d/k;
    sumSqHalf = sumSqHalf+d.*(half-s.map_half_w);
    s.aperture_by_seed_w(k,:) = circle;
    s.window_by_seed_w(k) = sum(map,'all');
    ledgers{k} = ledger;
end
s.ledger = vertcat(ledgers{:});
s.diagnostics = vertcat(diagnostics{:});
s.aperture_w = mean(s.aperture_by_seed_w,1);
[s.map_se_w,s.relative_l2_se] = mapUncertainty(s.map_w,sumSq,p.mc_count);
[s.map_half_se_w,s.relative_half_l2_se] = mapUncertainty(s.map_half_w,sumSqHalf,p.mc_count);
progress(1,'Mie 散射统计完成');
end

function [map,circle,ledger,diag] = traceSeed(p,seed,edges,radii,sphere,inversePhase,report)
N = p.packets;
L = p.distance_m;
a = p.absorption;
b = p.scattering;
fovCos = cosd(p.fov_deg);
packetPower = p.input_w/N;
launchRng = newStream(seed,1);
pathRng = newStream(seed,2);
angleRng = newStream(seed,3);
neeRng = newStream(seed,4);
divergence = p.wavelength_m/(pi*p.water_index*p.waist_m);
position = [randn(launchRng,N,2)*(p.waist_m/2) zeros(N,1)];
direction = [randn(launchRng,N,2)*(divergence/2) ones(N,1)];
direction = direction./sqrt(sum(direction.^2,2));
path = zeros(N,1);
scatterCount = zeros(N,1,'uint16');
status = zeros(N,1,'uint8');
ids = (1:N).';
map = zeros(p.grid);
historyScore = zeros(N,1);
historyROI = zeros(N,5);
firstROI = zeros(N,5);
likelihood = ones(N,1);
firstLayer = zeros(N,1);
directionHits = 0;
maxScatter = 10000;
round = 0;
lastReport = tic;
while ~isempty(ids)
    round = round+1;
    scaleStart = 1-1/round;
    scaleEnd = 1-1/(round+1);
    if toc(lastReport) > 1
        report(scaleStart,sprintf('输运第 %d 轮，剩余 %d 个光子包',round,numel(ids)));
        lastReport = tic;
    end
    u = direction(ids,:);
    q = position(ids,:);
    uz = u(:,3);
    distance = inf(size(uz));
    forward = uz > 0;
    backward = uz < 0;
    distance(forward) = (L-q(forward,3))./uz(forward);
    distance(backward) = -q(backward,3)./uz(backward);
    if any(distance < -1e-12)
        error('UWLD:ScatterSlab','光子越过出口面。');
    end
    distance = max(distance,0);
    if round==1 && p.stratified
    [freePath,likelihood,firstLayer] = first_flight_strata(distance,b,L,rand(pathRng,N,1),p.layer_proposal);
else
    freePath = -log1p(-rand(pathRng,numel(ids),1))/b;
end
    segment = min(distance,freePath);
    exits = distance <= freePath;
    position(ids,:) = q+u.*segment;
    path(ids) = path(ids)+segment;
    frontIds = ids(exits & forward);
    backIds = ids(exits & backward);
    position(frontIds,3) = L;
    position(backIds,3) = 0;
    status(frontIds) = 1;
    status(backIds) = 2;
    ids = ids(~exits);
    if isempty(ids)
        continue
    end
    before = direction(ids,:);
    scatterCount(ids) = scatterCount(ids)+1;
    if any(scatterCount(ids) >= maxScatter)
        error('UWLD:ScatterLimit','路径达到 10000 次散射的截断上限。');
    end
    if p.nee
        neeReport = @(f) report(scaleStart+(scaleEnd-scaleStart)*f, ...
            sprintf('第 %d 轮混合 NEE，已处理 %.0f%% 碰撞',round,100*f));
        [increment,scores,hits,regionScores] = scoreEvents(position(ids,:),before,path(ids),p,edges, ...
            fovCos,packetPower*likelihood(ids),sphere,inversePhase,neeRng,neeReport);
        map = map+increment;
        historyScore(ids) = historyScore(ids)+scores;
        historyROI(ids,:) = historyROI(ids,:)+regionScores;
        if round==1, firstROI(ids,:)=regionScores; end
        directionHits = directionHits+hits;
    end
    cosine = inversePhase(rand(angleRng,numel(ids),1));
    direction(ids,:) = rotate(before,cosine,2*pi*rand(angleRng,numel(ids),1));
end

remaining = exp(-a*path);
weight = (packetPower*likelihood).*remaining;
front = status == 1;
back = status == 2;
withinAngle = direction(:,3) >= fovCos;
selected = front & withinAngle & scatterCount > 0;
inWindow = withinBox(position,edges);
analogWindow = selected & inWindow;
if ~p.nee
    index = bins(position(analogWindow,1),position(analogWindow,2),edges,p.grid);
    map = reshape(accumarray(index,weight(analogWindow),[p.grid^2 1]),p.grid,p.grid);
    historyScore(analogWindow) = weight(analogWindow);
end
radiusSquared = sum(position(:,1:2).^2,2);
circle = zeros(size(radii));
direct = circle;
hits = circle;
circleSe = nan(size(radii));
for k = 1:numel(radii)
    disk = radiusSquared <= radii(k)^2;
    contribution = selected & disk;
    circle(k) = sum(weight(contribution));
    hits(k) = nnz(contribution);
    if hits(k) > 0 && N > 1
        circleSe(k) = sqrt(N)*std(weight.*contribution,0);
    end
    direct(k) = sum(weight(front & withinAngle & scatterCount == 0 & disk));
end
absorbed = packetPower*sum(likelihood.*(-expm1(-a*path)));
forwardW = sum(weight(front));
backwardW = sum(weight(back));
weightedLaunch = packetPower*sum(likelihood);
closure = (absorbed+forwardW+backwardW)/weightedLaunch-1;
windowW = sum(historyScore);
windowSE = NaN;
effectiveCount = 0;
if windowW > 0 && N > 1
    windowSE = sqrt(N)*std(historyScore,0);
    effectiveCount = windowW^2/sum(historyScore.^2);
end
if abs(sum(map,'all')-windowW) > max(1e-15*p.input_w, 1e-12*windowW)
    error('UWLD:ScatterBookkeeping','空间分箱与按父光子包累计的功率不一致。');
end
ledger = struct('seed',seed,'packets',N,'input_power_w',p.input_w, ...
    'absorbed_power_w',absorbed,'forward_power_w',forwardW,'backward_power_w',backwardW, ...
    'relative_closure_error',closure,'forward_count',nnz(front),'backward_count',nnz(back), ...
    'scatter_events',sum(double(scatterCount)),'circle_scattered_hits',hits, ...
    'circle_scattered_w',circle,'circle_direct_w',direct,'circle_history_se_w',circleSe, ...
    'analog_window_scattered_w',sum(weight(analogWindow)), ...
    'analog_window_scattered_hits',nnz(analogWindow),'scored_window_scattered_w',windowW, ...
    'window_history_se_w',windowSE,'window_effective_score_count',effectiveCount, ...
    'nee_scored_directions',directionHits);
membership = audit_regions(position(:,1:2),edges);
analogROI = weight.*(selected & membership);
if p.nee
    methodROI = historyROI;
else
    methodROI = analogROI;
end
assert(max(abs(methodROI(:,1)-historyScore)) <= 8*eps(packetPower));
diag = struct('seed',seed,'histories_w',methodROI,'analog_histories_w',analogROI,'first_histories_w',firstROI,'first_layers',firstLayer,'launch_likelihood',likelihood);
end

function [map,history,hits,roi] = scoreEvents(position,incident,path,p,edges,fovCos,packetPower,sphere,inversePhase,rng,report)
% 接收平面中每个点都在包围球的相切方向锥内。末段透射含未碰撞概率。
k = p.directions;
block = max(1,floor(131072/k));
m = size(position,1);
history = zeros(m,1);
roi = zeros(m,5);
e = p.distance_m-position(:,3);
axis = [-position(:,1:2) e];
distance = sqrt(sum(axis.^2,2));
radius = p.window_m/sqrt(2);
inside = distance <= radius;
axis(~inside,:) = axis(~inside,:)./distance(~inside);
axis(inside,1:2) = 0;
axis(inside,3) = 1;
[basis,side] = rotationBasis(axis);
sinSquared = (radius./distance(~inside)).^2;
delta = 2*ones(m,1);
delta(~inside) = sinSquared./(1+sqrt(max(0,1-sinSquared)));
omega = 2*pi*delta;
beta = 0.5*(omega >= 0.05);
eventPower = (packetPower/k).*exp(-p.absorption*path);
pSize = p.grid^2;
vector = zeros(pSize,1);
hits = 0;
muBinEdges = [-Inf; sphere.mu(2:end-1); Inf];
extinction = p.absorption+p.scattering;
lastReport = tic;
for first = 1:block:m
    if toc(lastReport) > 1
        report((first-1)/m);
        lastReport = tic;
    end
    event = (first:min(first+block-1,m)).';
    id = repmat(event,k,1);
    count = numel(id);
    u = rand(rng,count,3);
    capDelta = delta(id).*u(:,1);
    direction = rotateInBasis(axis(id,:),basis(id,:),side(id,:),1-capDelta, ...
        2*pi*u(:,2),sqrt(capDelta.*max(0,2-capDelta)));
    physical = u(:,3) < beta(id);
    direction(physical,:) = rotate(incident(id(physical),:), ...
        inversePhase(u(physical,1)),2*pi*u(physical,2));
    accepted = direction(:,3) >= fovCos;
    id = id(accepted);
    direction = direction(accepted,:);
    lastLength = e(id)./direction(:,3);
    projected = position(id,1:2)+lastLength.*direction(:,1:2);
    valid = withinBox(projected,edges);
    id = id(valid);
    direction = direction(valid,:);
    lastLength = lastLength(valid);
    projected = projected(valid,:);
    if isempty(id)
        continue
    end
    cosine = sum(incident(id,:).*direction,2);
    bin = discretize(cosine,muBinEdges);
    phase = sphere.cdf_density_per_sr(bin);
    % 已落入窗口的方向在锥内，留浮点舍入余量。
    inCone = inside(id) | sum(axis(id,:).*direction,2) >= 1-delta(id)-32*eps;
    proposal = (1-beta(id)).*inCone./omega(id)+beta(id).*phase;
    if any(proposal <= 0)
        error('UWLD:ScatterProposal','窗口内的 NEE 方向缺少有效提议密度。');
    end
    value = eventPower(id).*(phase./proposal).*exp(-extinction*lastLength);
    index = bins(projected(:,1),projected(:,2),edges,p.grid);
    vector = vector+accumarray(index,value,[pSize 1]);
    history(event) = accumarray(id-first+1,value,[numel(event) 1]);
    membership = audit_regions(projected,edges);
    roi(event,1) = history(event);
    for region = 2:size(membership,2)
        good = membership(:,region);
        if any(good)
            roi(event,region) = accumarray(id(good)-first+1,value(good),[numel(event) 1]);
        end
    end
    hits = hits+nnz(value>0);
end
map = reshape(vector,p.grid,p.grid);
end

function out = rotate(u,cosine,azimuth)
[basis,side] = rotationBasis(u);
sine = sqrt(max(0,(1-cosine).*(1+cosine)));
out = rotateInBasis(u,basis,side,cosine,azimuth,sine);
end

function [basis,side] = rotationBasis(u)
% Same cross products as reference x u and u x basis, with one basis per event.
basis = [-u(:,2),u(:,1),zeros(size(u,1),1)];
near = abs(u(:,3)) > 0.9;
basis(near,1) = 0;
basis(near,2) = -u(near,3);
basis(near,3) = u(near,2);
basis = basis./sqrt(sum(basis.^2,2));
side = [u(:,2).*basis(:,3)-u(:,3).*basis(:,2), ...
        u(:,3).*basis(:,1)-u(:,1).*basis(:,3), ...
        u(:,1).*basis(:,2)-u(:,2).*basis(:,1)];
end

function out = rotateInBasis(u,basis,side,cosine,azimuth,sine)
out = u.*cosine+sine.*(basis.*cos(azimuth)+side.*sin(azimuth));
out = out./sqrt(sum(out.^2,2));
end

function yes = withinBox(position,edges)
yes = all(position(:,1:2) >= edges(1) & position(:,1:2) < edges(end),2);
end

function index = bins(x,y,edges,n)
dx = (edges(end)-edges(1))/n;
ix = min(n,floor((x-edges(1))/dx)+1);
iy = min(n,floor((y-edges(1))/dx)+1);
index = iy+(ix-1)*n;
end

function stream = newStream(seed,substream)
stream = RandStream('mrg32k3a','Seed',seed);
stream.Substream = substream;
end

function result = sumPairs(m)
result = m(1:2:end,1:2:end)+m(1:2:end,2:2:end)+m(2:2:end,1:2:end)+m(2:2:end,2:2:end);
end

function [standardError,relative] = mapUncertainty(estimate,sumSquares,count)
relative = NaN;
standardError = nan(size(estimate));
denominator = norm(estimate,'fro');
if count > 1 && denominator > 0
    standardError = sqrt(max(0,sumSquares)/(count*(count-1)));
    relative = norm(standardError,'fro')/denominator;
end
end

function membership = audit_regions(xy,edges)
window = withinBox(xy,edges);
maxCoordinate = max(abs(xy(:,1:2)),[],2);
radiusSquared = sum(xy(:,1:2).^2,2);
membership = [window, window & maxCoordinate<=3e-3, ...
    window & maxCoordinate>=9e-3, window & radiusSquared<=(.55e-3)^2, ...
    window & radiusSquared<=(3e-3)^2];
end
