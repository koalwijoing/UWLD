function r = uwld_wave(p, progress, phase_frames)
%UWLD_WAVE 相位屏、冻结流和分步菲涅耳传播。
%   r.power_w 的维度为 y、x、帧，元素为每像素功率 W。
%   光场在水中以 lambda_0/n 传播，相位 PSD 保留 Python 的真空波数。
%   对应 wave6b.py、wave_supplement.py、low_band.py 和
%   spectrum_benchmark.py。随机序列使用 MATLAB 的生成器。
if nargin < 2 || isempty(progress)
    progress = @(~,~) [];
end
% 研究接口可选保存指定帧实际施加的逐层相位，默认不分配此数组。
if nargin < 3
    phase_frames = [];
end
if ~isempty(phase_frames)
    validateattributes(phase_frames,{'numeric'},{'vector','integer','positive','<=',p.frames,'increasing'});
    assert(p.turbulence,'保存相位屏需要开启湍流。');
end
n = p.grid;
assert(isscalar(n) && n >= 4 && mod(n,2) == 0, 'FFT 网格须为偶数。');
dx = p.window_m/n;
x = ((0:n-1) - n/2)*dx;
[X,Y] = meshgrid(x,x);
f = [0:n/2-1, -n/2:-1]/p.window_m;
[F_x,F_y] = meshgrid(f,f);
t = (0:p.frames-1)'/p.fps;

pointing = uwld_source_pointing(p,t);
moving = any(diff(pointing,1,1)~=0,'all');
kMedium = 2*pi*p.water_index/p.wavelength_m;
assert(all(abs(kMedium*tan(pointing(:,3:4)))<pi/dx,'all'), ...
    'UWLD:PointingNyquist','发射倾角超过该网格的 Nyquist 角度，请增密网格或减小倾角。');
initial = launch(p,pointing(1,:),X,Y,kMedium,dx);
propagation = -1i*pi*(p.wavelength_m/p.water_index)*p.distance_m*(F_x.^2 + F_y.^2);

r = struct('x_m',x,'edges_m',[x-dx/2, x(end)+dx/2], ...
    'time_s',t,'pixel_area_m2',dx^2,'spectrum_parameters',struct(), ...
    'window_power_w',zeros(p.frames,1));
if ~p.turbulence
    clean = abs(propagate(initial,exp(propagation))).^2*dx^2;
    r.power_w = repmat(clean,1,1,p.frames);
    if moving
        singleStep = exp(propagation);
        for j = 2:p.frames
            field = launch(p,pointing(j,:),X,Y,kMedium,dx);
            r.power_w(:,:,j) = abs(propagate(field,singleStep)).^2*dx^2;
        end
    end
    r.window_power_w = reshape(sum(r.power_w,[1 2]),[],1);
    progress(1,'无湍流菲涅耳传播完成');
    return
end

spectrum = string(p.turbulence_spectrum);
assert(ismember(spectrum,["nikishov","kolmogorov","von_karman"]), '湍流谱型无效。');
assert(ismember(p.layers,[20 40 80 160]), '相位屏层数须为 20、40、80 或 160。');
q = p.subharmonic_levels;
assert(ismember(q,[0 3 6]), '子谐波须为 0、3 或 6 级。');
assert(q == 0 || p.layers == 160, '3／6 级子谐波须使用 160 层。');
[cn2,r.spectrum_parameters] = matchedSpectrum(p,spectrum);
r.spectrum_parameters.subharmonic_levels = q;
geometry = uwld_turbulence_geometry(p);
r.spectrum_parameters.geometry = geometry;
layer_models = layer_settings(p,spectrum,cn2);
if numel(layer_models)>1
    r.spectrum_parameters.layer_profile = p.phase_profile;
end

% 20/40/80 层由 80 个细深度单元分组。160 层各用独立增量。
% 当一个传播层跨越两种冻结流速度时，先各自平移，再相加。
nFine = 80;
if p.layers == 160
    nFine = 160;
end
finePerLayer = nFine/p.layers;
cellsPerSpeed = nFine/8;
breaks = unique([0:finePerLayer:nFine, 0:cellsPerSpeed:nFine]);
layerIndex = floor(breaks(1:end-1)/finePerLayer) + 1;
speedIndex = floor(breaks(1:end-1)/cellsPerSpeed) + 1;
velocity = [0.0020,0.0002;0.0012,-0.0011;-0.0009,0.0014;0.0018,0.0008; ...
           -0.0010,-0.0012;0.0011,0.0017;-0.0014,0.0005;0.0008,-0.0017];
if string(p.velocity_mode) == "uniform"
    velocity(:,:) = repmat([p.vx_m_s, p.vy_m_s],8,1);
end

halfColumns = 1:n/2+1;
kappaX = 2*pi*F_x(:,halfColumns);
kappaY = 2*pi*F_y(:,halfColumns);
dk = 2*pi/p.window_m;
phaseScale = 2*pi*(2*pi/p.wavelength_m)^2*p.distance_m/nFine;
gain = fft_gain(layer_models(1),kappaX,kappaY,spectrum,geometry,dk,phaseScale,n);
nativeRng = RandStream('mt19937ar','Seed',p.wave_seed);
coeff = complex(zeros(n,numel(halfColumns),numel(layerIndex)));
for j = 1:numel(layerIndex)
    if numel(layer_models)>1 && j>1 && layerIndex(j)~=layerIndex(j-1)
        gain = fft_gain(layer_models(layerIndex(j)),kappaX,kappaY,spectrum,geometry,dk,phaseScale,n);
    end
    if j == 1 || mod(j,8) == 0
        progress(0.15*(j-1)/numel(layerIndex),sprintf('生成相位屏 %d/%d',breaks(j),nFine));
    end
    grouped = complex(zeros(n,numel(halfColumns)));
    for cellNumber = breaks(j)+1:breaks(j+1)
        whiteFFT = fft2(randn(nativeRng,n,n));
        grouped = grouped + whiteFFT(:,halfColumns).*gain;
    end
    coeff(:,:,j) = grouped;
end

if q > 0
    [basis,lowCoeff,lowFrequency] = lowModes(p,spectrum,layer_models,geometry,phaseScale,dk,X,Y,q);
    fineVelocity = repelem(velocity,cellsPerSpeed,1);
    velocityDot = lowFrequency*fineVelocity.';
end

halfStep = exp(propagation/(2*p.layers));
fullStep = exp(propagation/p.layers);
start = propagate(initial,halfStep);
mirrorRows = [1, n:-1:2];
mirrorColumns = n/2:-1:2;
firstTerm = [1,find(diff(layerIndex))+1];
lastTerm = [firstTerm(2:end)-1,numel(layerIndex)];
block = 20; % 对应 6E 协议的子谐波计算块。
framesToCompute = p.frames;
if ~any(velocity,'all') && ~moving
    % 冻结流速度全零时，每帧的相位屏完全相同。
    framesToCompute = 1;
end
power = zeros(n,n,framesToCompute);
phase_capture = zeros(n,n,p.layers,numel(phase_frames),'like',power);
if q == 0
    lowCoeff = []; velocityDot = []; basis = [];
end
ctx = struct('t',t,'velocity',velocity,'kappaX',kappaX,'kappaY',kappaY, ...
    'halfColumns',numel(halfColumns),'start',start,'moving',moving,'p',p, ...
    'pointing',pointing,'X',X,'Y',Y,'kMedium',kMedium,'dx',dx, ...
    'halfStep',halfStep,'fullStep',fullStep,'block',block,'q',q, ...
    'lowCoeff',lowCoeff,'velocityDot',velocityDot,'basis',basis, ...
    'firstTerm',firstTerm,'lastTerm',lastTerm,'coeff',coeff,'speedIndex',speedIndex, ...
    'mirrorRows',mirrorRows,'mirrorColumns',mirrorColumns,'n',n);
pool = [];
if isempty(phase_frames)
    % 各帧只依赖同一组相位屏系数和该帧时刻，彼此独立；线程池逐帧并行，结果与串行逐位相同。
    pool = uwld_parallel_pool(framesToCompute,framesToCompute*n^2*p.layers*5e-8);
end
if isempty(pool)
    for frame = 1:framesToCompute
        capture = find(phase_frames==frame | framesToCompute==1);
        progress(0.15+0.85*(frame-1)/framesToCompute,sprintf('波动传播 %d/%d 帧',frame,framesToCompute));
        [power(:,:,frame),phases] = frame_power(frame,ctx,~isempty(capture));
        for capture_index = capture(:).'
            phase_capture(:,:,:,capture_index) = phases;
        end
    end
else
    chunk = pool.NumWorkers;
    for first = 1:chunk:framesToCompute
        frames = first:min(first+chunk-1,framesToCompute);
        progress(0.15+0.85*(first-1)/framesToCompute, ...
            sprintf('波动传播 %d/%d 帧 · %d 线程并行',first,framesToCompute,pool.NumWorkers));
        part = zeros(n,n,numel(frames));
        parfor k = 1:numel(frames)
            part(:,:,k) = frame_power(frames(k),ctx,false);
        end
        power(:,:,frames) = part;
    end
end
if ~isempty(phase_frames)
    r.phase_rad = phase_capture;
    r.phase_time_s = t(phase_frames);
end
r.window_power_w = reshape(sum(power,[1 2]),[],1);
if framesToCompute == p.frames
    r.power_w = power;
else
    r.power_w = repmat(power,1,1,p.frames);
    r.window_power_w = repmat(r.window_power_w,p.frames,1);
end
progress(1,'波动传播完成');
end

function [power,phases] = frame_power(frame,c,keepPhases)
% 单帧分步传播。运算与运算顺序与原逐帧循环相同。
n = c.n;
p = c.p;
phases = [];
if keepPhases, phases = zeros(n,n,p.layers); end
seconds = c.t(frame);
shifts = complex(zeros(n,c.halfColumns,8));
for speed = 1:8
    shifts(:,:,speed) = exp(-1i*seconds*(c.velocity(speed,1)*c.kappaX + c.velocity(speed,2)*c.kappaY));
end
u = c.start;
if c.moving && frame>1
    u = propagate(launch(p,c.pointing(frame,:),c.X,c.Y,c.kMedium,c.dx),c.halfStep);
end
for first = 1:c.block:p.layers
    last = min(first+c.block-1,p.layers);
    if c.q > 0
        lowAtTime = c.lowCoeff(:,first:last).*exp(-1i*seconds*c.velocityDot(:,first:last));
        lowPhase = c.basis*[2*real(lowAtTime); -2*imag(lowAtTime)];
    end
    for layer = first:last
        j0 = c.firstTerm(layer);
        shifted = c.coeff(:,:,j0).*shifts(:,:,c.speedIndex(j0));
        for j = j0+1:c.lastTerm(layer)
            shifted = shifted + c.coeff(:,:,j).*shifts(:,:,c.speedIndex(j));
        end
        % 补齐二维实 FFT 的负 x 半谱。Nyquist 行列已经置零。
        fullCoefficients = [shifted, conj(shifted(c.mirrorRows,c.mirrorColumns))];
        phase = ifft2(fullCoefficients,'symmetric')*n^2;
        if c.q > 0
            phase = phase + reshape(lowPhase(:,layer-first+1),n,n);
        end
        if keepPhases, phases(:,:,layer) = phase; end
        u = u.*exp(1i*phase);
        if layer == p.layers
            u = propagate(u,c.halfStep);
        else
            u = propagate(u,c.fullStep);
        end
    end
end
power = abs(u).^2*c.dx^2;
end

function out = propagate(field, transfer)
out = ifft2(fft2(field).*transfer);
end

function field = launch(p,pointing,X,Y,kMedium,dx)
envelope = exp(-((X-pointing(1)).^2 + (Y-pointing(2)).^2)/p.waist_m^2);
phase = kMedium*(tan(pointing(3))*X+tan(pointing(4))*Y);
launchPower = sum(envelope.^2,'all')*dx^2;
assert(launchPower>0 && isfinite(launchPower),'发射光束未被网格采样。');
field = envelope.*exp(1i*phase)*sqrt(p.input_w/launchPower);
end

function layers = layer_settings(p,spectrum,cn2)
layers = struct('p',p,'cn2',cn2);
if ~isfield(p,'phase_profile') || isempty(p.phase_profile), return; end
profile = p.phase_profile;
validateattributes(profile,{'numeric'},{'finite','real','2d','ncols',3});
assert(size(profile,1)>=2 && profile(1,1)==0 && profile(end,1)==1 && ...
    all(diff(profile(:,1))>0) && all(profile(:,2)>=0 & profile(:,3)>0), ...
    'UWLD:PhaseProfile','湍流剖面需为递增的归一化光程 0–1、χT≥0、ε>0。');
depth = ((1:p.layers)'-0.5)/p.layers;
sample = interp1(profile(:,1),profile(:,2:3),depth,'linear');
layers = repmat(layers,1,p.layers);
for j = 1:p.layers
    p.chi_t = sample(j,1);
    p.epsilon = sample(j,2);
    layers(j).p = p;
    layers(j).cn2 = matchedSpectrum(p,spectrum);
end
end

function gain = fft_gain(layer,kx,ky,spectrum,geometry,dk,phaseScale,n)
mass = screenCellPSD(layer.p,kx,ky,spectrum,layer.cn2,geometry,dk)*phaseScale*dk^2;
mass(1,1)=0; mass(n/2+1,:)=0; mass(:,end)=0;
gain = sqrt(mass)/n;
end

function [cn2,details] = matchedSpectrum(p,model)
% 与当前 Python 选择谱型逻辑相同：在指定间距匹配连续结构函数。
cn2 = 1;
details = struct('model',char(model),'random_generator','MATLAB RandStream', ...
    'matching_method','none','outer_scale_m',[],'inner_scale_m',[]);
if model == "nikishov"
    return
end
rho = min(0.002,p.window_m/4);
phaseScale = 2*pi*(2*pi/p.wavelength_m)^2*p.distance_m;
k = logspace(-10,6,32769);
argument = rho*k;
u = argument < 1e-3;
kernel = 1-besselj(0,argument);
z = argument(u).^2;
kernel(u) = z/4.*(1-z/16+z.^2/576);
reference = 4*pi*phaseScale*trapz(k,k.*refractivePSD(p,k,"nikishov",1).*kernel);
if model == "kolmogorov"
    alpha = 5/3;
    integral = gamma(1-alpha/2)/(2^alpha*alpha*gamma(1+alpha/2));
    targetPerUnit = 4*pi*phaseScale*0.033*integral*rho^alpha;
else
    targetPerUnit = 4*pi*phaseScale*trapz(k,k.*refractivePSD(p,k,model,1).*kernel);
    details.outer_scale_m = 0.1;
    details.inner_scale_m = 0.001;
end
assert(targetPerUnit > 0 && isfinite(targetPerUnit) && isfinite(reference), ...
    '谱型匹配的结构函数超出数值范围。');
cn2 = reference/targetPerUnit;
details.matching_method = 'continuous_phase_structure_to_nikishov';
details.rho_ref_m = rho;
details.matched_dphi_rad2 = reference;
details.effective_cn2_m_neg_two_thirds = cn2;
end

function psd = refractivePSD(p,k,model,cn2)
if model == "von_karman"
    kOuter = 2*pi/0.1;
    kInner = 5.92/0.001;
    psd = 0.033*cn2*(k.^2+kOuter^2).^(-11/6).*exp(-(k/kInner).^2);
    return
end
zero = k == 0;
k(zero) = 1;
if model == "nikishov"
    eta = (p.nu^3/p.epsilon)^0.25;
    etaK = k*eta;
    d = 8.284*etaK.^(4/3) + 12.978*etaK.^2;
    mixture = exp(-0.01863*d) + exp(-0.00019*d)/p.omega^2 ...
              - 2*exp(-0.00941*d)/p.omega;
    psd = 0.388e-8*p.epsilon^(-1/3)*p.chi_t*k.^(-11/3).* ...
          (1+2.35*etaK.^(2/3)).*mixture;
else
    psd = 0.033*cn2*k.^(-11/3);
end
psd(zero) = 0;
end

function psd = screenCellPSD(p,kx,ky,model,cn2,geometry,cell_width)
if strcmp(geometry.sampling,'center')
    psd = screenPSD(p,kx,ky,model,cn2,geometry);
    return
end
% 四点 Gauss–Legendre 积分的二维张量积。DC 主频单元由子谐波分级覆盖。
nodes = [-.861136311594053 -.339981043584856 .339981043584856 .861136311594053]/2;
weights = [.347854845137454 .652145154862546 .652145154862546 .347854845137454]/2;
psd = zeros(size(kx));
for i = 1:4
    for j = 1:4
        psd = psd + weights(i)*weights(j)*screenPSD(p, ...
            kx+nodes(i)*cell_width,ky+nodes(j)*cell_width,model,cn2,geometry);
    end
end
end

function psd = screenPSD(p,kx,ky,model,cn2,geometry)
k = hypot(kx,ky);
if geometry.projected_ratio == 1
    psd = geometry.psd_multiplier*refractivePSD(p,geometry.transverse_scale*k,model,cn2);
    return
end
% k_z=0 相位屏近似下，椭球对称轴投影到横截面。
% 横向变换的行列式维持连续谱坐标变换的一致性。
along = kx*cosd(geometry.azimuth_deg) + ky*sind(geometry.azimuth_deg);
across = ky*cosd(geometry.azimuth_deg) - kx*sind(geometry.azimuth_deg);
psd = geometry.psd_multiplier * refractivePSD(p,geometry.transverse_scale* ...
    hypot(geometry.projected_ratio*along,across),model,cn2);
end

function [basis,c,k] = lowModes(p,model,layers,geometry,phaseScale,dk,X,Y,q)
% 每级四组独立共轭对，频率步长为 dk/3^j。
width = dk./(3.^repelem((1:6)',4));
pairs = repmat([1,0;-1,1;0,1;1,1],6,1);
vectors = pairs.*width;
variance = zeros(24,numel(layers));
for j = 1:numel(layers)
    variance(:,j) = screenCellPSD(layers(j).p,vectors(:,1),vectors(:,2), ...
        model,layers(j).cn2,geometry,width).*(phaseScale*width.^2);
end
lowRng = RandStream('mrg32k3a','Seed',p.wave_seed);
lowRng.Substream = 66520; % 独立于原生 FFT，实现 3/6 级嵌套前缀。
noiseReal = randn(lowRng,24,p.layers);
noiseImag = randn(lowRng,24,p.layers);
modes = 1:4*q;
c = complex(noiseReal(modes,:),noiseImag(modes,:)).*sqrt(variance(modes,:)/2);
k = vectors(modes,:);
phaseArgument = X(:)*k(:,1).' + Y(:)*k(:,2).';
% 去掉窗口中心的活塞，并用 cos(theta)-1 的稳定形式。
basis = [-2*sin(phaseArgument/2).^2,sin(phaseArgument)];
end

