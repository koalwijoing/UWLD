function r2c_diag()
% R2-C 预注册诊断（冻结协议 camera.diagnostic_if_not_negligible；判定之后运行，不改判定）。
% 判定为“不可忽略”后，检验 C 与 B 的差是否可由 C 图的 MC 噪声解释：
%   B~ = max(0, Bmap + joint_SE_W .* z)，z 为标准正态（mrg32k3a 种子 686003，按 [288,288,20,3] 一次抽取），
%   再用与正式运行相同的共同随机数（mrg32k3a 686001，第 k 张图用子流 k）成像并定位，写 原始/camera_Btilde.mat。
% 成像与定位函数从冻结版 r2c_run.m 原样拼接（本文件 columns() 起的部分与 r2c_run.m 逐字节相同）。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
project = fileparts(research);
s4 = fullfile(research,'阶段四配对功率矩独立验收_20261130');
s5 = fullfile(research,'阶段五_物理标定与接收链_20261130');
seq = fullfile(research,'动态散射阶段四短序列_20261129');
addpath(project);
proto = jsondecode(fileread(fullfile(here,'冻结协议.json')));
cfg5 = jsondecode(fileread(fullfile(s5,'冻结协议.json')));
cam = jsondecode(fileread(fullfile(s4,'相机协议.json')));
cam.magnifications = cam.magnifications(:).';
cam.exposure_s = cam.exposure_s(:).';
cam.bg_e_per_s = cam.bg_e_per_s(:).';
fprintf('R2C DIAG MATLAB %s\n',version);
s = load(fullfile(seq,'结果','连续光场与统计.mat'),'Bmap','joint_SE_W','ballistic','x_m','t_s','wave_seeds');
perturb = RandStream('mrg32k3a','Seed',686003);
z = randn(perturb,size(s.Bmap));
field = max(0,s.Bmap+s.joint_SE_W.*z);
fprintf('R2C DIAG perturbation: clipped pixels %d of %d\n',nnz(s.Bmap+s.joint_SE_W.*z<0),numel(z));
stream = RandStream('mrg32k3a','Seed',proto.camera.crn.seed);
t0 = tic; c0 = cputime;
[R,raw,meta] = camera_condition(s,field,cam,cfg5,stream,"Btilde");
out = fullfile(here,'原始','camera_Btilde.mat');
atomic(out,struct('R',R,'columns',{columns()},'condition','Btilde','raw1',raw{1},'raw2',raw{2},'meta1',meta{1},'meta2',meta{2}));
fprintf('R2C CAMERA Btilde images=%d records=%d cpu=%.1f s wall=%.1f s\n',size(meta{1},1)+size(meta{2},1),size(R,1),cputime-c0,toc(t0));
fprintf('R2C SHA camera_Btilde.mat %s\n',file_sha256(out));
end

function c = columns()
c = {'camera_id','grid','wave_seed','frame','t_s','power_mw','exposure_s','background_level','repeat', ...
    'correction','method','error_um','one_pixel','in_roi','finite','saturation_fraction', ...
    'x_mm','y_mm','truth_x_mm','truth_y_mm','peak_snr'};
end

function [R,raw,meta] = camera_condition(s,field,cam,cfg5,stream,label)
% 成像段逐行复制自 阶段四 u6_camera.m；定位段逐行复制自 阶段五 p5_camera.m。
% stream 为空时沿用当前全局随机流（回归）；否则把全局流设为 stream，并在第 m 张图前置 Substream=m（共同随机数）。
s.wave_seeds = double(s.wave_seeds);
x = s.x_m(:).';
n = numel(x);
[X,Y] = meshgrid(x);
frames = numel(s.t_s)-1;
count = 2*2*3*3*numel(s.wave_seeds)*frames*cam.camera_repeats;
R = zeros(count*12,21);
raw = cell(1,2);
meta = cell(1,2);
r = 0;
m = 0;
if ~isempty(stream), RandStream.setGlobalStream(stream); end
for grid = 1:2
    mgn = cam.magnifications(grid);
    ratio = round(cam.pixel_m/mgn/(x(2)-x(1)));
    assert(abs(cam.pixel_m/mgn/(x(2)-x(1))-ratio)<1e-10);
    ax = mean(reshape(x,ratio,[]),1);
    eligible = find(abs(ax)<=.003);
    xcam = ax(eligible);
    [XX,YY] = meshgrid(xcam);
    background_shape = max(.1,1+.35*XX/.003)+.8*exp(-((XX-.0014).^2+(YY+.0011).^2)/(2*.00045^2));
    pixels = numel(xcam);
    mm = cfg5.camera.region_mm;
    region = max(abs(XX),abs(YY))>=cfg5.camera.border_min_mm/1000;
    keepRadius = (xcam(2)-xcam(1));
    width = 2*floor((cfg5.camera.local_opening_width_mm/1000)/keepRadius/2)+1;
    F = [ones(numel(XX),1), XX(:)*1000/mm, YY(:)*1000/mm];
    rawg = zeros(pixels,pixels,count/2,'uint16');
    metag = zeros(count/2,12);
    kraw = 0;
    for w = 1:numel(s.wave_seeds)
        for f = 1:frames
            dt = s.t_s(f+1)-s.t_s(f);
            for e = 1:numel(cam.exposure_s)
                ex = cam.exposure_s(e);
                assert(ex<=dt);
                mu = ex/(2*dt);
                gain = (1-mu)*field(:,:,f,w)+mu*field(:,:,f+1,w);
                truthImage = (1-mu)*s.ballistic(:,:,f,w)+mu*s.ballistic(:,:,f+1,w);
                truth = moment(truthImage,X,Y);
                cropped = rebin(gain,n,ratio);
                cropped = cropped(eligible,eligible);
                assert(all(cropped>=0,'all'));
                for input = [1,5]
                    signal = cropped*input*cam.optical_tap*ex*cam.quantum_efficiency/(6.62607015e-34*299792458/cam.photon_wavelength_m);
                    for b = 1:numel(cam.bg_e_per_s)
                        if b==1, spatial = ones(pixels); else, spatial = background_shape; end
                        bg = cam.bg_e_per_s(b)*ex*spatial;
                        dark = cam.dark_e_per_s*ex;
                        expected = signal+bg+dark;
                        pe = signal(:)./sqrt(expected(:)+cam.read_e^2);
                        peakSNR = max(pe);
                        for rep = 1:cam.camera_repeats
                            m = m+1;
                            if ~isempty(stream), stream.Substream = m; end
                            trueElectrons = poisson_exact(expected);
                            electrons = min(trueElectrons,cam.fullwell_e)+cam.read_e*randn(pixels);
                            dn = uint16(round(max(0,min(cam.fullwell_e,electrons))*(2^cam.bits-1)/cam.fullwell_e));
                            saturated = mean(double(dn(:))==(2^cam.bits-1));
                            kraw = kraw+1;
                            rawg(:,:,kraw) = dn;
                            metag(kraw,:) = [m,s.wave_seeds(w),f,s.t_s(f),input,ex,b,rep,truth,peakSNR,saturated];
                            img = double(dn);
                            sat = img>=cfg5.camera.saturation_dn;
                            bg0 = median(img(region));
                            back = plane_fit(img,F,region&~sat,bg0,cfg5.camera);
                            affine = max(0,img-back);
                            er = movmin(movmin(affine,width,1),width,2);
                            opened = movmax(movmax(er,width,1),width,2);
                            backgrounds = {max(0,img-bg0),affine,max(0,affine-opened)};
                            for correction = 1:3
                                sig = backgrounds{correction};
                                for method = 1:4
                                    a = locate(sig,XX,YY,method);
                                    dist = norm(a-truth);
                                    good = all(isfinite(a));
                                    in = good && all(abs(a)<=mm/1000);
                                    r = r+1;
                                    R(r,:) = [m,grid,s.wave_seeds(w),f,s.t_s(f),input,ex,b,rep,correction,method, ...
                                        dist*1e6,dist<=keepRadius,in,good,mean(sat,'all'),a*1e3,truth*1e3,peakSNR];
                                end
                            end
                            if mod(m,1000)==0
                                fprintf('R2C PROGRESS %s %d/%d images\n',label,m,count);
                            end
                        end
                    end
                end
            end
        end
    end
    assert(kraw==size(rawg,3));
    raw{grid} = rawg;
    meta{grid} = metag;
end
assert(m==count && r==count*12);
end

function same = link_files(s4,s5,cfg5,resdir,caseName,label,prefix)
% 慢衰落段逐行复制自 阶段五 p5_link.m；接收机参数与阶段五相同。
old = fullfile(s4,'100帧独立扩展','结果');
ref = cfg5.link;
p = uwld_defaults();
p.grid = cfg5.wave_case.grid;
p.frames = 1;
p.turbulence = false;
p.nee = false;
p.packets = ref.photons_per_group;
p.mc_count = ref.photon_groups;
p.mc_seed = ref.photon_seed;
p.decision_noise_rms_a = ref.decision_noise_rms_a;
p.noise_model = 'equivalent';
radii = [p.main_radius_m p.comparison_radius_m];
assert(p.distance_m==cfg5.wave_case.distance_m && isequal(radii,cfg5.wave_case.aperture_m.'));
receiver = uwld_receiver_settings(p);
each = cell(3,1);
seeds = cfg5.wave_case.wave_seeds;
for i = 1:numel(seeds)
    a = readtable(fullfile(old,sprintf('序列%d_ABC功率与形态.csv',seeds(i))),'VariableNamingRule','preserve');
    a = a(strcmp(a.case,caseName),:);
    assert(height(a)==100 && isequal(a.frame,(1:100).') && all(a.seed==seeds(i)));
    each{i} = table(repmat(label,200,1),repelem(radii.',100), ...
        [a.R3_W;a.R055_W],repmat(a.seed,2,1),repmat(a.frame,2,1),repmat(a.t_s,2,1),true(200,1), ...
        'VariableNames',{'method','radius_m','power_w','seed','frame','time_s','included'});
end
opts = struct('tx_avg_w',p.input_w/2,'receiver',receiver);
slow = uwld_ook(vertcat(each{:}),p.input_w,opts);
assert(height(slow.rows)==600 && all(slow.summary.frames_used==100));
assert(all(abs(slow.rows.power_on_w-slow.rows.power_w)<=1e-15));
[on,sd] = uwld_receiver_noise(receiver,slow.rows.power_on_w);
slow.rows.decision_margin_db = 10*log10((on./(2*sd)).^2);
rowsFile = fullfile(resdir,[prefix '逐帧.csv']);
sumFile = fullfile(resdir,[prefix '汇总.csv']);
writetable(slow.rows,rowsFile,'Encoding','UTF-8');
writetable(slow.summary,sumFile,'Encoding','UTF-8');
same = [file_sha256(rowsFile)==file_sha256(fullfile(s5,'结果','5m慢衰落OOK逐帧.csv')), ...
        file_sha256(sumFile)==file_sha256(fullfile(s5,'结果','5m慢衰落OOK汇总.csv'))];
fprintf('R2C SHA %s %s\n',[prefix '逐帧.csv'],file_sha256(rowsFile));
fprintf('R2C SHA %s %s\n',[prefix '汇总.csv'],file_sha256(sumFile));
end

function verify_fingerprint(here)
file = fullfile(here,'运行前输入指纹.csv');
assert(isfile(file),'R2C:fingerprint','缺少 运行前输入指纹.csv。');
opts = detectImportOptions(file,'Encoding','UTF-8','Delimiter',',');
opts = setvartype(opts,{'name','path','sha256'},'string');
T = readtable(file,opts);
for i = 1:height(T)
    h = file_sha256(T.path(i));
    assert(lower(h)==lower(T.sha256(i)),'R2C:fingerprint','%s 在冻结后发生变化，按协议中止。',T.path(i));
end
fprintf('R2C FINGERPRINT %d files identical to pre-run record\n',height(T));
end

% ---- 以下函数逐行复制自 阶段四 u6_camera.m（rebin、moment、locate、poisson_exact）与 阶段五 p5_camera.m（plane_fit） ----

function a=rebin(a,n,f)
P=sum(a,'all');
a=reshape(sum(reshape(a,f,n/f,n),1),n/f,n);
a=reshape(sum(reshape(a.',f,n/f,n/f),1),n/f,n/f).';
assert(abs(sum(a,'all')-P)<=1e-12*P);
end

function a=moment(I,X,Y)
a=[sum(I.*X,'all'),sum(I.*Y,'all')]/sum(I,'all');
end

function c=locate(I,X,Y,method)
[peak,k]=max(I(:));
if ~isfinite(peak) || peak<=0
    c=[NaN,NaN]; return
end
switch method
    case 1
        c=[X(k),Y(k)];
    case 2
        c=moment(I,X,Y);
    case 3
        c=moment(I.*(I>=.2*peak),X,Y);
    case 4
        keep=I>=.1*peak;
        x=X(keep)*1e3; y=Y(keep)*1e3;
        v=I(keep)/peak; w=sqrt(v);
        A=[ones(size(x)),x,y,x.^2,x.*y,y.^2].*w;
        if rank(A)<6
            c=[NaN,NaN]; return
        end
        q=A\(log(v).*w);
        H=[q(4),q(5)/2;q(5)/2,q(6)];
        if ~all(eig(H)<0) || rcond(H)<1e-10
            c=[NaN,NaN];
        else
            c=(-.5*(H\q(2:3))).'*1e-3;
        end
end
end

function v=poisson_exact(lambda)
% Invert the Poisson CDF using MATLAB's regularized upper gamma function.
u=rand(size(lambda));
lo=-ones(size(lambda));
hi=ceil(lambda+8*sqrt(lambda+1)+12);
grow=gammainc(lambda,hi+1,'upper')<u;
while any(grow,'all')
    hi(grow)=2*hi(grow)+1;
    grow=gammainc(lambda,hi+1,'upper')<u;
end
while true
    active=hi-lo>1;
    if ~any(active,'all'), break; end
    index=find(active);
    mid=floor((lo(index)+hi(index))/2);
    below=gammainc(lambda(index),mid+1,'upper')<u(index);
    lo(index(below))=mid(below);
    hi(index(~below))=mid(~below);
end
v=hi;
end

function bg=plane_fit(img,F,mask,baseline,cfg)
% Fit a robust local plane to border samples only; clipped DN do not enter the fit.
D=F(mask(:),:);
y=img(mask);
if numel(y)<9 || rank(D)<3
    bg=baseline*ones(size(img));
    return
end
q=D\y;
for k=1:cfg.robust_iterations
    r=y-D*q;
    noise=max(1,1.4826*median(abs(r-median(r))));
    weight=sqrt(min(1,cfg.huber_c*noise./max(abs(r),eps)));
    q=(D.*weight)\(y.*weight);
end
bg=max(0,reshape(F*q,size(img)));
end

function h = file_sha256(path)
fid = fopen(path,'r'); assert(fid>0,'无法读取 %s',path);
bytes = fread(fid,Inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
h = string(lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[])));
end

function atomic(path,s)
tmp = [path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end
