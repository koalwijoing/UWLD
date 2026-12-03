function plan_impact_check()
% 修改方案起草时的影响估算（只读：不跑新仿真，不改生产代码、历史结果与冻结协议）。
% 对生产案例（5 m、10 m 同条件案例，结果/ 下 10 m 两个 MC 种子案例）与三个 10 m 重捕研究的各场景逐帧：
%   把静态光晕平移到该帧弹道质心（光晕原点 = t=0 指向下的几何光束中心，与 uwld_run.m 的 center_m 相同；
%   平移函数 bilinear_shift / shift_int 与 R2-C′ r2cp_run.m 同名函数逐字节相同），统计
%   (1) 窗口内光晕功率保留比例（零填充只发生在网格边缘）；
%   (2) 若链路孔径功率也改用随动光晕：3 mm 与 0.55 mm 孔径（中心在弹道质心或光轴原点）的接收功率变化
%       20·log10((Pb+Sc)/(Pb+Sf))，Pb 为孔径内弹道功率，Sf、Sc 为固定与随动光晕的孔径功率。
% 10 m 重捕研究的压力与双光斑场景按其冻结的 uwld_reacquisition_frames 构造（与 audit_truth_shift.m 相同）。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
project = fileparts(research);
addpath(project);                               % 只调用 uwld_disk_cells、uwld_source_pointing（只读）
outdir = fullfile(here,'结果');
if ~isfolder(outdir), mkdir(outdir); end
fprintf('IMPACT MATLAB %s\n',version);
same = fullfile(research,'5m与10m同条件验证_20261127');
cases = {
    'case_5m',      fullfile(same,'UWLD_20261127_193539_710_tp1df88d8d_afb4_43f6_9438_9a097a8288b8');
    'case_10m',     fullfile(same,'UWLD_20261127_193635_522_tp986e20fc_2190_47f1_b5dd_180e18e1f791');
    'case_10m_mc2', fullfile(project,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38')};
radii = [3e-3 0.55e-3];
frames = {}; summ = {};
for c = 1:size(cases,1)
    A = load(fullfile(cases{c,2},'仿真结果.mat'),'runs');
    if iscell(A.runs), r = A.runs{1}; else, r = A.runs; end
    clear A
    x = r.x_m(:).'; edges = r.edges_m(:).'; S = r.scattering.map_w;
    c0 = origin(r.parameters);
    if c==2, S10 = S; x10 = x; e10 = edges; c010 = c0; end
    for k = 1:numel(r.waves)
        [F,T] = frames_impact(cases{c,1},r.wave_seeds(k),"natural",r.waves{k}.ballistic_map_w,S,x,edges,c0,radii);
        frames{end+1} = F; summ{end+1} = T; %#ok<AGROW>
        report(T);
    end
    clear r
end
studies = {'10m新种子与失光重捕_20261128', false; '10m重捕后持续跟踪_20261128', true; '10m重捕定位改进_20261128', false};
waveDirs = cellfun(@(s) fullfile(research,s), studies(:,1), 'UniformOutput', false);
done = strings(0);
for s = 1:size(studies,1)
    cfg = jsondecode(fileread(fullfile(research,studies{s,1},'协议.json')));
    seeds = cfg.wave_seeds(:).';
    if isfield(cfg,'development_wave_seed'), seeds = [cfg.development_wave_seed seeds]; end %#ok<AGROW>
    for seed = seeds
        v = load(find_wave(waveDirs,seed));
        assert(v.meta.seed==seed && max(abs(v.x_m(:).'-x10))<1e-15);
        scen = ["natural","stress"];
        if studies{s,2}, scen(end+1) = "secondary"; end %#ok<AGROW>
        for sn = scen
            key = seed+"_"+sn;
            if any(done==key), continue; end    % 同一种子与场景在多个研究中构造相同，只算一次
            done(end+1) = key; %#ok<AGROW>
            Bonly = build_maps(v,S10,cfg,sn~="natural",sn=="secondary");
            [F,T] = frames_impact(studies{s,1},seed,sn,Bonly,S10,x10,e10,c010,radii);
            frames{end+1} = F; summ{end+1} = T; %#ok<AGROW>
            report(T);
        end
    end
end
writetable(vertcat(summ{:}),fullfile(outdir,'随动光晕影响汇总.csv'),'Encoding','UTF-8');
writetable(vertcat(frames{:}),fullfile(outdir,'随动光晕影响逐帧.csv'),'Encoding','UTF-8');
fprintf('IMPACT DONE scenarios %d frames %d\n',numel(summ),height(vertcat(frames{:})));
end

function c0 = origin(p)
% 与 uwld_run.m 第 52–53 行相同：t=0 指向下的几何光束中心（静态光晕按此指向计算）。
launch = uwld_source_pointing(p,0);
c0 = launch(1,1:2)+p.distance_m*tan(launch(1,3:4));
end

function [F,T] = frames_impact(label,seed,scenario,B,S,x,edges,c0,radii)
dx = mean(diff(x));
nt = size(B,3);
cb = NaN(nt,2); kept = NaN(nt,1);
dB = NaN(nt,2,2);                               % 帧 × 孔径 × 中心（1 = 弹道质心，2 = 光轴原点）
for f = 1:nt
    b = B(:,:,f);
    pb = sum(b,'all');
    if ~(pb>0), continue; end
    cb(f,:) = [sum(b,1)*x.',sum(b,2).'*x.']/pb;
    sh = (cb(f,:)-c0)/dx;
    H = bilinear_shift(S,sh(1),sh(2));
    kept(f) = sum(H,'all')/sum(S,'all');
    centers = [cb(f,:); 0 0];
    for a = 1:numel(radii)
        for q = 1:2
            disk = uwld_disk_cells(x,edges,dx,radii(a),centers(q,:));
            if isempty(disk.index), continue; end
            Pb = sum(disk.weight.*b(disk.index));
            Sf = sum(disk.weight.*S(disk.index));
            Sc = sum(disk.weight.*H(disk.index));
            dB(f,a,q) = 20*log10((Pb+Sc)/(Pb+Sf));
        end
    end
end
shiftUm = 1e6*vecnorm(cb-c0,2,2);
F = table(repmat(string(label),nt,1),repmat(seed,nt,1),repmat(string(scenario),nt,1),(0:nt-1).', ...
    cb(:,1),cb(:,2),shiftUm,kept,dB(:,1,1),dB(:,2,1),dB(:,1,2),dB(:,2,2), ...
    'VariableNames',{'source','seed','scenario','frame0','cb_x_m','cb_y_m','shift_um','halo_kept', ...
    'dB_beam_R3','dB_beam_R055','dB_axis_R3','dB_axis_R055'});
ok = isfinite(kept);
mx = @(v) max(abs(v(ok)));
T = table(string(label),seed,string(scenario),nnz(ok),c0(1),c0(2),sqrt(mean(shiftUm(ok).^2)),max(shiftUm(ok)), ...
    min(kept(ok)),mx(dB(:,1,1)),mx(dB(:,2,1)),mx(dB(:,1,2)),mx(dB(:,2,2)), ...
    'VariableNames',{'source','seed','scenario','frames','origin_x_m','origin_y_m','shift_rms_um','shift_max_um', ...
    'halo_kept_min','max_abs_dB_beam_R3','max_abs_dB_beam_R055','max_abs_dB_axis_R3','max_abs_dB_axis_R055'});
end

function report(T)
fprintf('IMPACT %s seed %d %s frames %d shift rms %.0f max %.0f um kept_min %.4f |dB| beam R3 %.4f R055 %.4f axis R3 %.4f R055 %.4f\n', ...
    T.source,T.seed,T.scenario,T.frames,T.shift_rms_um,T.shift_max_um,T.halo_kept_min, ...
    T.max_abs_dB_beam_R3,T.max_abs_dB_beam_R055,T.max_abs_dB_axis_R3,T.max_abs_dB_axis_R055);
end

function Bonly = build_maps(v,scatter,cfg,stress,secondary) %#ok<INUSL>
% 弹道部分与 audit_truth_shift.m 的 build_maps 相同（冻结的 uwld_reacquisition_frames 去掉静态散射图）。
nt = numel(v.time_s);
frame0 = (0:nt-1).';
Bonly = v.ballistic_w;
if ~stress, return; end
isDark = false(nt,1);
cuts = [cfg.short_loss_frame0_inclusive.';cfg.long_loss_frame0_inclusive.'];
for k=1:size(cuts,1)
    isDark = isDark | (frame0>=cuts(k,1) & frame0<=cuts(k,2));
end
for k = find(frame0>cfg.long_loss_frame0_inclusive(2)).'
    raw = v.ballistic_w(:,:,k);
    delta = reshape(cfg.post_long_return_shift_native_pixels_xy,1,2);
    shifted = translate(raw,delta);
    if secondary && frame0(k)>=cfg.secondary_first_frame0 && frame0(k)<=cfg.secondary_last_frame0
        ramp = min([1,(frame0(k)-cfg.secondary_first_frame0+1)/cfg.secondary_ramp_frames, ...
            (cfg.secondary_last_frame0-frame0(k)+1)/cfg.secondary_ramp_frames]);
        alpha = cfg.secondary_max_fraction*ramp;
        direction = 1-2*mod(v.meta.seed,2);
        other = translate(raw,delta+[direction*cfg.secondary_separation_px 0]);
        shifted = (1-alpha)*shifted+alpha*other;
    end
    Bonly(:,:,k) = shifted;
end
Bonly(:,:,isDark) = 0;
end

function out = translate(img,xy)
n = size(img,1);
cols = max(1,1-xy(1)):min(n,n-xy(1));
rows = max(1,1-xy(2)):min(n,n-xy(2));
out = zeros(size(img));
out(rows+xy(2),cols+xy(1)) = img(rows,cols);
end

function f = find_wave(dirs,seed)
for i = 1:numel(dirs)
    f = fullfile(dirs{i},sprintf('波动_%d.mat',seed));
    if isfile(f), return; end
end
error('IMPACT:wave','找不到波动 %d',seed);
end

function out = bilinear_shift(img,sx,sy)
% 按原生像元数 (sx, sy) 平移：整数部分零填充平移，小数部分四图双线性加权；sx = sy = 0 时逐位返回原图。
kx = floor(sx); ky = floor(sy);
ax = sx-kx; ay = sy-ky;
out = (1-ax)*(1-ay)*shift_int(img,kx,ky)+ax*(1-ay)*shift_int(img,kx+1,ky) ...
    +(1-ax)*ay*shift_int(img,kx,ky+1)+ax*ay*shift_int(img,kx+1,ky+1);
end

function out = shift_int(img,kx,ky)
% 整数平移：列（x）移 kx、行（y）移 ky，零填充；与 10 m 研究冻结的 translate 同一约定。
n = size(img,1);
cols = max(1,1-kx):min(n,n-kx);
rows = max(1,1-ky):min(n,n-ky);
out = zeros(size(img));
out(rows+ky,cols+kx) = img(rows,cols);
end

