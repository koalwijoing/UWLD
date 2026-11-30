function audit_truth_shift()
% 生产相机口径审计（只读：不跑新仿真，不改任何生产代码、历史结果或冻结协议）。
% 生产代码把同一张静态散射图叠到每帧弹道上，并以“弹道 + 静态光晕”的全窗质心作定位真值
% （uwld_tracking.m:68–71、各 10 m 研究冻结的 uwld_reacquisition_frames、uwld_build_dataset.m:72–77）。
% 本脚本逐帧计算该真值与弹道质心之差 Δ = c_joint − c_ballistic：
%   A. 三个生产案例（5 m 与 10 m 同条件案例；结果/ 下 10 m、2 个 MC 种子的弱光案例）的全部波动种子，自然场景；
%   B. 三个 10 m 重捕研究的波动种子，按其冻结的 uwld_reacquisition_frames 原样构造自然、压力
%      （长失光后只平移弹道、静态散射不动）与双光斑压力场景；弹道质心用同一构造去掉散射图得到。
% 质心公式与生产代码逐字相同：[sum(M,1)*x.', sum(M,2).'*x.']/sum(M,'all')。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
project = fileparts(research);
outdir = fullfile(here,'结果');
if ~isfolder(outdir), mkdir(outdir); end
fprintf('AUDIT MATLAB %s\n',version);
same = fullfile(research,'5m与10m同条件验证_20261127');
cases = {
    'case_5m',      fullfile(same,'UWLD_20261127_193539_710_tp1df88d8d_afb4_43f6_9438_9a097a8288b8');
    'case_10m',     fullfile(same,'UWLD_20261127_193635_522_tp986e20fc_2190_47f1_b5dd_180e18e1f791');
    'case_10m_mc2', fullfile(project,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38')};
rows = {}; summ = {}; halo = {};
for c = 1:size(cases,1)
    A = load(fullfile(cases{c,2},'仿真结果.mat'),'runs');
    if iscell(A.runs), r = A.runs{1}; else, r = A.runs; end
    clear A
    x = r.x_m(:).';
    sc = r.scattering.map_w;
    if c==2, s10 = sc; x10 = x; end
    halo{end+1} = halo_row(cases{c,1},r,sc,x); %#ok<AGROW>
    for k = 1:numel(r.waves)
        B = r.waves{k}.ballistic_map_w;
        [T,S] = frames_delta(cases{c,1},r.wave_seeds(k),"natural",B,B+sc,x,sc);
        rows{end+1} = T; summ{end+1} = S; %#ok<AGROW>
        fprintf('CASE %s seed %d delta_rms %.2f um max %.2f um share %.4f\n',cases{c,1},r.wave_seeds(k), ...
            1e6*S.delta_rms_m,1e6*S.delta_max_m,S.halo_share);
    end
    clear r B
end
studies = {'10m新种子与失光重捕_20261128', false; '10m重捕后持续跟踪_20261128', true; '10m重捕定位改进_20261128', false};
waveDirs = cellfun(@(s) fullfile(research,s), studies(:,1), 'UniformOutput', false);
for s = 1:size(studies,1)
    cfg = jsondecode(fileread(fullfile(research,studies{s,1},'协议.json')));
    src = strtrim(fileread(fullfile(research,studies{s,1},'frozen','案例路径_10m.txt')));
    assert(strcmpi(strrep(src,'\','/'),strrep(cases{2,2},'\','/')),'研究 %s 未使用同一 10 m 案例',studies{s,1});
    seeds = cfg.wave_seeds(:).';
    if isfield(cfg,'development_wave_seed'), seeds = [cfg.development_wave_seed seeds]; end %#ok<AGROW>
    for seed = seeds
        v = load(find_wave(waveDirs,seed));
        assert(v.meta.seed==seed && max(abs(v.x_m(:).'-x10))<1e-15,'波动 %d 网格不符',seed);
        scen = ["natural","stress"];
        if studies{s,2}, scen(end+1) = "secondary"; end %#ok<AGROW>
        for sn = scen
            [Bonly,M,dark] = build_maps(v,s10,cfg,sn~="natural",sn=="secondary");
            [T,S] = frames_delta(studies{s,1},seed,sn,Bonly,M,x10,s10);
            T.dark = dark;
            rows{end+1} = T; summ{end+1} = S; %#ok<AGROW>
            fprintf('STUDY %s seed %d %s delta_rms %.2f um max %.2f um\n',studies{s,1},seed,sn, ...
                1e6*S.delta_rms_m,1e6*S.delta_max_m);
        end
    end
end
for k = 1:numel(rows)
    if ~ismember('dark',rows{k}.Properties.VariableNames), rows{k}.dark = false(height(rows{k}),1); end
end
writetable(vertcat(halo{:}),fullfile(outdir,'静态光晕占比.csv'),'Encoding','UTF-8');
writetable(vertcat(summ{:}),fullfile(outdir,'真值偏移汇总.csv'),'Encoding','UTF-8');
writetable(vertcat(rows{:}),fullfile(outdir,'逐帧真值偏移.csv'),'Encoding','UTF-8');
fprintf('AUDIT DONE rows %d\n',height(vertcat(rows{:})));
end

function [Bonly,M,isDark] = build_maps(v,scatter,cfg,stress,secondary)
% 与冻结的 uwld_reacquisition_frames 构造逐行对应；Bonly 为同一构造去掉静态散射图。
nt = numel(v.time_s);
frame0 = (0:nt-1).';
Bonly = v.ballistic_w;
M = v.ballistic_w+scatter;
isDark = false(nt,1);
if stress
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
        M(:,:,k) = shifted+scatter;
        Bonly(:,:,k) = shifted;
    end
    M(:,:,isDark) = 0;
    Bonly(:,:,isDark) = 0;
end
end

function out = translate(img,xy)
n = size(img,1);
cols = max(1,1-xy(1)):min(n,n-xy(1));
rows = max(1,1-xy(2)):min(n,n-xy(2));
out = zeros(size(img));
out(rows+xy(2),cols+xy(1)) = img(rows,cols);
end

function [T,S] = frames_delta(label,seed,scenario,Bonly,M,x,sc)
% 逐帧弹道质心 cb、生产真值 cj（含固定静态光晕）与 Δ = cj − cb。总功率为 0 的帧记 NaN。
nt = size(M,3);
cb = NaN(nt,2); cj = NaN(nt,2); pb = zeros(nt,1);
for k = 1:nt
    b = Bonly(:,:,k);
    spot = M(:,:,k);
    pb(k) = sum(b,'all');
    total = sum(spot,'all');
    if total>0
        cj(k,:) = [sum(spot,1)*x.',sum(spot,2).'*x.']/total;
    end
    if pb(k)>0
        cb(k,:) = [sum(b,1)*x.',sum(b,2).'*x.']/pb(k);
    end
end
ch = [sum(sc,1)*x.',sum(sc,2).'*x.']/sum(sc,'all');
d = cj-cb;
T = table(repmat(string(label),nt,1),repmat(seed,nt,1),repmat(string(scenario),nt,1),(0:nt-1).', ...
    cb(:,1),cb(:,2),cj(:,1),cj(:,2),d(:,1),d(:,2),pb, ...
    'VariableNames',{'source','seed','scenario','frame0','cb_x_m','cb_y_m','cj_x_m','cj_y_m', ...
    'delta_x_m','delta_y_m','ballistic_w'});
ok = all(isfinite(d),2);
dn = vecnorm(d(ok,:),2,2);
off = vecnorm(cb(ok,:)-ch,2,2);
p = polyfit(cb(ok,1),cj(ok,1),1);
S = table(string(label),seed,string(scenario),nnz(ok),sum(sc,'all')/mean(pb(ok)), ...
    sqrt(mean(off.^2)),max(off),sqrt(mean(dn.^2)),max(dn),p(1), ...
    'VariableNames',{'source','seed','scenario','frames','halo_share','offset_rms_m','offset_max_m', ...
    'delta_rms_m','delta_max_m','slope_x'});
end

function H = halo_row(label,r,sc,x)
pb = [];
for k = 1:numel(r.waves)
    pb = [pb; squeeze(sum(r.waves{k}.ballistic_map_w,[1 2]))]; %#ok<AGROW>
end
ch = [sum(sc,1)*x.',sum(sc,2).'*x.']/sum(sc,'all');
p = r.parameters;
se = NaN;
if isfield(r.scattering,'relative_l2_se'), se = r.scattering.relative_l2_se; end
H = table(string(label),p.distance_m,p.mc_count,numel(r.waves),numel(r.time_s),numel(x),mean(diff(x)), ...
    sum(sc,'all'),mean(pb),sum(sc,'all')/mean(pb),ch(1),ch(2),se, ...
    'VariableNames',{'case','distance_m','mc_count','wave_count','frames','grid_n','pitch_m', ...
    'halo_w','ballistic_mean_w','halo_share','halo_cx_m','halo_cy_m','halo_rel_l2_se'});
end

function f = find_wave(dirs,seed)
for i = 1:numel(dirs)
    f = fullfile(dirs{i},sprintf('波动_%d.mat',seed));
    if isfile(f), return; end
end
error('AUDIT:wave','找不到波动 %d',seed);
end
