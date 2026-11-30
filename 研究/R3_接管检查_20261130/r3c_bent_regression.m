function r3c_bent_regression()
% R3 接管检查：legacy 弯曲入窗条件连接的真实历史路径回归（只读）。
% 1) 从阶段六 36 个 legacy MAT（逐个核对 SHA256）按任务书判据重新找出
%    “直线外推出窗、真实曲线入窗”的条件连接；
% 2) 重建对应快照的冻结场（与归档 B 图逐位核对），用阶段六曲线推进 MEX
%    从归档碰撞点、归档末段方向重放，核对出口、FOV、入窗与孔径归属；
% 3) 在同一方向上计算 legacy 提议密度、R3 v2 的 q_mix 与重要性权重；
% 4) 扫描 R3 v1/v2 归档，统计其实际抽到的弯曲入窗连接与末段权重分布。
% 输出只写本目录；历史目录只读。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
stage6 = fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
r3dir = fullfile(research,'动态散射_R3_估计器验证');
dep = fullfile(research,'动态散射估计器与应用验收_20261129');
series = fullfile(research,'阶段四配对功率矩独立验收_20261130');
short = fullfile(research,'动态散射阶段四短序列_20261129');
% 与 r3_run.m 相同的路径顺序，随后由 u4_setup 追加其依赖。
addpath(r3dir,dep,series,stage6);
cfg = jsondecode(fileread(fullfile(stage6,'冻结协议.json')));
p = u4_setup(dep);
p.packets = cfg.parents_per_group;
p.fps = 25;
fprintf('R3C MATLAB %s\n', version);
for fn = ["p6_advance","p6_ray_mex","ds_medium","u7_wave_selected","r3_multiple", ...
        "r3_qarea","r3_phase_pdf","r3_area_dir","ds_first_flight","uwld_scatter_phase","s3_advance"]
    w = which(fn,'-all');
    fprintf('R3C WHICH %s -> %s\n', fn, strjoin(cellstr(w),' | '));
end

L = p.distance_m; half = p.window_m/2; K = cfg.base_K; N = cfg.parents_per_group;
packet = p.input_w/N; a = p.absorption; b = p.scattering*p.mie;
cext = p.absorption+p.scattering; cosFov = cosd(p.fov_deg);
radii = [p.main_radius_m, p.comparison_radius_m];
sphere = uwld_scatter_phase(p);
inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
pdfTab = diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
fprintf('R3C PARAM L=%g half=%g K=%d N=%d a=%g b=%g fov=%g terminal=%g steps=%d\n', ...
    L,half,K,N,a,b,p.fov_deg,cfg.terminal_m,cfg.steps);

manifest = read_manifest(fullfile(stage6,'SHA256.csv'));

%% 1. 在 36 个 legacy 归档中重找弯曲入窗连接
files = dir(fullfile(stage6,'原始','legacy_*.mat'));
assert(numel(files)==36,'legacy 归档应为 36 个。');
recs = {};
totalCond = 0;
scan = zeros(0,6);
for f = files'
    tok = sscanf(f.name,'legacy_%d_%d_%d.mat');
    full = fullfile(f.folder,f.name);
    key = ['原始/' f.name];
    assert(isKey(manifest,key),'清单缺少 %s',key);
    assert(strcmpi(file_sha256(full),manifest(key)),'SHA256 不符：%s',f.name);
    S = load(full,'events','history');
    [sel,X,INC,V,margin] = curved_candidates(S.events,S.history,L,half);
    totalCond = totalCond + numel(sel);
    out = find(margin > 1e-8);
    scan(end+1,:) = [tok(:).', numel(sel), numel(out), sum(S.events(sel(out),18))]; %#ok<AGROW>
    for k = out(:).'
        e = S.events(sel(k),:);
        r = struct('wave',tok(1),'frame',tok(2),'mc',tok(3),'file',f.name, ...
            'event',e,'x',X(k,:),'inc',INC(k,:),'v',V(k,:),'margin_m',margin(k), ...
            'prefix_m',e(14),'prefix_dn_m',e(22));
        recs{end+1} = r; %#ok<AGROW>
    end
end
rec = [recs{:}];
fprintf('R3C SCAN legacy files=36 conditional_window_hits=%d curved_entries=%d max_overshoot_um=%.4f\n', ...
    totalCond, numel(rec), 1e6*max([rec.margin_m]));
writematrix(scan,fullfile(here,'legacy_扫描逐组.csv'));

%% 2. 重建冻结场并逐条重放
pairs = unique([[rec.wave]',[rec.frame]'],'rows');
out = cell(numel(rec),1);
mediaTime = zeros(0,3);
for seed = unique(pairs(:,1))'
    frames = pairs(pairs(:,1)==seed,2)';
    q = p; q.wave_seed = seed; q.frames = max(frames);
    tStart = tic;
    u7_wave_selected(q,[],@shot,frames);
    fprintf('R3C WAVE seed=%d frames=%s total_wall_s=%.1f\n',seed,mat2str(frames),toc(tStart));
end

    function shot(frame,t,W,phase)
        tm = tic;
        qq = p; qq.wave_seed = seed; qq.packets = N;
        M = ds_medium(qq,phase,cfg.steps);
        M.profile = 1; M.grid_half = M.half; M.use_mex = true;
        F = W*exp(-(p.absorption+p.scattering)*p.distance_m);
        Q = (F+circshift(F,-1,2))/2;
        B = (Q+circshift(Q,-1,1))/2;
        if frame<=20
            archived = fullfile(short,'原始帧',sprintf('wave%d_frame%03d.mat',seed,frame));
        else
            archived = fullfile(series,'100帧独立扩展','原始',sprintf('main_%d_%03d.mat',seed,frame));
        end
        prior = load(archived,'B');
        err = max(abs(prior.B.map_w-B),[],'all');
        assert(err<1e-18,'冻结场重建与归档 B 图不一致。');
        fine = M; fine.hmax = M.hmax/2;
        idx = find([rec.wave]==seed & [rec.frame]==frame);
        for i = idx
            out{i} = replay(rec(i),M,fine);
        end
        mediaTime(end+1,:) = [seed,frame,toc(tm)];
        fprintf('R3C FIELD seed=%d frame=%d t=%.2f s B_err=%.3g W records=%d build+replay_s=%.2f\n', ...
            seed,frame,t,err,numel(idx),toc(tm));
    end

    function o = replay(r,M,fine)
        e = r.event; x = r.x; inc = r.inc; v = r.v;
        d = L - x(3);
        [ep,od,len,code,~,dn] = p6_advance(x,v,Inf,L,M);
        [ep2,~,len2,code2] = p6_advance(x,v,Inf,L,fine);
        [eps_,~,~,codeS] = p6_advance(x,v,Inf,L,[]);   % 均匀介质直线
        win = all(ep(1:2)>=-half & ep(1:2)<half);
        win2 = all(ep2(1:2)>=-half & ep2(1:2)<half);
        winS = all(eps_(1:2)>=-half & eps_(1:2)<half);
        circ = sum(ep(1:2).^2)<=radii.^2;
        % legacy 提议密度
        [pdf,qLeg] = legacy_density(x,inc,v);
        % 由阶段六首程分层复算发射权重，复算归档功率
        rs = RandStream('mrg32k3a','Seed',r.mc); rs.Substream = 2;
        [~,wl] = ds_first_flight(rand(rs,N,1),b,L);
        Precalc = packet*wl(e(1))*exp(-a*r.prefix_m)*pdf/qLeg*exp(-cext*e(15))/K;
        % R3 v2：用真实 r3_multiple，以均匀球面分支逐位生成同一方向
        uv = [1/16,(v(3)+1)/2,mod(atan2(v(2),v(1)),2*pi)/(2*pi)];
        rnd = repmat(reshape(uv,1,1,3),1,8,1);
        [vv,pdf3,qmix3] = r3_multiple(sphere,inversePhase,x,inc,rnd,p);
        [qmix,parts] = r3_qmix(x,inc,v);
        o = struct();
        o.depth_m = d; o.prefix_m = r.prefix_m; o.order = e(2); o.parent = e(1); o.slot = e(4);
        o.overshoot_um = 1e6*r.margin_m;
        o.straight_exit_mm = 1e3*eps_(1:2); o.straight_code = codeS; o.straight_in_window = winS;
        o.exit_mm = 1e3*ep(1:2); o.arch_exit_mm = 1e3*e(5:6);
        o.exit_diff_m = max(abs(ep-e(5:7))); o.dir_diff = max(abs(od-e(8:10)));
        o.leg_diff_m = abs(len-e(15)); o.dn_diff_m = abs(dn-e(23));
        o.code = code; o.fov_pass = od(3)>=cosFov; o.exit_cos = od(3);
        o.in_window = win; o.arch_window = e(19)==1;
        o.circle3 = circ(1); o.circle055 = circ(2); o.arch_circle = e(20:21);
        o.fine_exit_shift_m = max(abs(ep2-ep)); o.fine_in_window = win2 && code2==1; o.fine_leg_diff_m = abs(len2-len);
        o.inside_edge_um = 1e6*(half - max(abs(ep(1:2))));
        o.p_mie = pdf; o.q_legacy = qLeg; o.w_legacy = pdf/qLeg;
        o.q_mix = qmix; o.q_mix_fn = qmix3(1); o.vgen_diff = max(abs(vv(1,:)-v)); o.p_fn = pdf3(1);
        o.q_parts = parts; o.w_r3v2 = pdf/qmix; o.floor_ok = qmix >= (1/8)/(4*pi);
        o.q_strat = parts(3)+parts(4)+parts(5);   % R2 分层只含三块面积提议
        o.P_arch = e(18); o.P_recalc = Precalc; o.P_rel = Precalc/e(18)-1; o.launch_w = wl(e(1));
        o.P_r3v2_terminal_equiv = e(18)*qLeg/qmix;   % 同一前缀、同一末段在 R3 v2 下的末段权重换算
    end

%% 3. 汇总并写表
T = table();
for i = 1:numel(rec)
    r = rec(i); o = out{i};
    T = [T; table(i,r.wave,r.frame,r.mc,o.parent,o.order,o.slot,o.depth_m,o.prefix_m, ...
        r.x(1)*1e3,r.x(2)*1e3,o.overshoot_um,o.straight_exit_mm(1),o.straight_exit_mm(2),o.straight_in_window, ...
        o.exit_mm(1),o.exit_mm(2),o.inside_edge_um,o.exit_diff_m,o.dir_diff,o.leg_diff_m,o.dn_diff_m, ...
        o.code,o.fov_pass,o.exit_cos,o.in_window,o.arch_window,o.circle3,o.circle055, ...
        o.fine_exit_shift_m,o.fine_in_window, ...
        o.p_mie,o.q_legacy,o.w_legacy,o.q_mix,o.q_mix_fn,o.vgen_diff,o.w_r3v2,o.floor_ok,o.q_strat, ...
        o.q_parts(1),o.q_parts(2),o.q_parts(3),o.q_parts(4),o.q_parts(5), ...
        o.P_arch,o.P_recalc,o.P_rel,o.launch_w,o.P_r3v2_terminal_equiv, ...
        'VariableNames',{'id','wave','frame','mc','parent','order','slot','depth_m','prefix_m', ...
        'x_mm','y_mm','overshoot_um','straight_exit_x_mm','straight_exit_y_mm','straight_in_window', ...
        'curved_exit_x_mm','curved_exit_y_mm','curved_inside_edge_um','exit_diff_m','exit_dir_diff','leg_diff_m','dn_diff_m', ...
        'exit_code','fov_pass','exit_cos','in_window_replay','in_window_archived','in_3mm','in_055mm', ...
        'half_step_exit_shift_m','half_step_in_window', ...
        'p_mie_sr','q_legacy_sr','w_legacy','q_mix_sr','q_mix_r3_multiple_sr','v_regen_diff','w_r3v2','q_mix_floor_ok','q_r2strat_sr', ...
        'q_uniform_part','q_mie_part','q_center_part','q_mid_part','q_outer_part', ...
        'P_archived_W','P_recalc_W','P_recalc_rel','launch_weight','P_r3v2_terminal_equiv_W'})]; %#ok<AGROW>
end
writetable(T,fullfile(here,'弯曲路径回归.csv'),'Encoding','UTF-8');
for i = 1:height(T)
    fprintf(['R3C REC %d w%d f%d mc%d par%d ord%d slot%d d=%.4fm over=%.4fum straight_in=%d curved_in=%d ' ...
        'edge_in=%.3fum exitdiff=%.2g dirdiff=%.2g legdiff=%.2g dndiff=%.2g code=%d fov=%d half_step_shift=%.2g in=%d ' ...
        'p=%.4g qLeg=%.4g wLeg=%.4g qmix=%.4g(fn %.4g) wR3=%.4g floor=%d qStrat=%g Prel=%.2g P=%.4g W\n'], ...
        T.id(i),T.wave(i),T.frame(i),T.mc(i),T.parent(i),T.order(i),T.slot(i),T.depth_m(i),T.overshoot_um(i), ...
        T.straight_in_window(i),T.in_window_replay(i),T.curved_inside_edge_um(i),T.exit_diff_m(i),T.exit_dir_diff(i), ...
        T.leg_diff_m(i),T.dn_diff_m(i),T.exit_code(i),T.fov_pass(i),T.half_step_exit_shift_m(i),T.half_step_in_window(i), ...
        T.p_mie_sr(i),T.q_legacy_sr(i),T.w_legacy(i),T.q_mix_sr(i),T.q_mix_r3_multiple_sr(i),T.w_r3v2(i), ...
        T.q_mix_floor_ok(i),T.q_r2strat_sr(i),T.P_recalc_rel(i),T.P_archived_W(i));
end
[~,~,grp] = unique([T.mc,T.parent,T.order,T.slot],'rows');
fprintf('R3C DISTINCT (mc,parent,order,slot) groups=%d of %d records\n', max(grp), height(T));
for g = 1:max(grp)
    fprintf('R3C GROUP %d -> records %s\n', g, mat2str(find(grp==g)'));
end
writematrix(mediaTime,fullfile(here,'快照重建耗时.csv'));

%% 4. R3 v1/v2 归档：实际抽到的弯曲入窗连接与末段重要性权重
designs = {'r3v2_78db505fe7d5507e_*.mat','r3v2'; 'r3_638000_*.mat','r3v1'};
Wt = table();
for k = 1:size(designs,1)
    ff = dir(fullfile(r3dir,'原始',designs{k,1}));
    for f = ff'
        S = load(fullfile(f.folder,f.name),'events','history','cpu_s');
        [sel,X,INC,V,margin] = curved_candidates(S.events,S.history,L,half);
        [qmix,~] = r3_qmix(X,INC,V);
        pd = r3_phase_pdf(INC,V,sphere);
        wgt = pd./qmix;
        hit = margin > 1e-8;
        Wt = [Wt; table(string(designs{k,2}),string(f.name),numel(sel),nnz(hit), ...
            sum(S.events(sel(hit),18)),sum(S.events(sel,18)),median(wgt),pct(wgt,99),max(wgt), ...
            max([wgt(hit);NaN]),S.cpu_s, ...
            'VariableNames',{'design','file','cond_window_hits','curved_entries','curved_W','cond_window_W', ...
            'w_median','w_p99','w_max','w_curved_max','cpu_s'})]; %#ok<AGROW>
    end
end
% 对照：legacy 638000 第 1 帧四组的末段权重分布
ff = dir(fullfile(stage6,'原始','legacy_638000_001_*.mat'));
for f = ff'
    S = load(fullfile(f.folder,f.name),'events','history','cpu_s');
    [sel,X,INC,V,margin] = curved_candidates(S.events,S.history,L,half);
    [pd,qL] = legacy_density(X,INC,V);
    wgt = pd./qL; hit = margin > 1e-8;
    Wt = [Wt; table("legacy",string(f.name),numel(sel),nnz(hit),sum(S.events(sel(hit),18)), ...
        sum(S.events(sel,18)),median(wgt),pct(wgt,99),max(wgt),max([wgt(hit);NaN]),S.cpu_s, ...
        'VariableNames',Wt.Properties.VariableNames)]; %#ok<AGROW>
end
writetable(Wt,fullfile(here,'R3归档末段权重与弯曲入窗.csv'),'Encoding','UTF-8');
disp(Wt);
fprintf('R3C DONE\n');

%% 局部函数
    function [pdf,qLeg] = legacy_density(X,INC,V)
        target = [-X(:,1:2), L-X(:,3)];
        dist = vecnorm(target,2,2); ax = target./dist;
        coneR = [sqrt(2)*half, radii];
        delta = 2*ones(size(X,1),3);
        outsideC = dist>coneR;
        frac = min(1,(coneR./dist).^2);
        delta(outsideC) = frac(outsideC)./(1+sqrt(1-frac(outsideC)));
        mix = [.20,.36,.36,.08];
        mu = min(1,max(-1,sum(V.*INC,2)));
        j = discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
        pdf = pdfTab(j);
        inside = sum(V.*ax,2) >= 1-delta | delta==2;
        qLeg = mix(1)*pdf + sum(mix(2:4).*inside./(2*pi*delta),2);
    end

    function [q,parts] = r3_qmix(X,INC,V)
        % 与 r3_multiple.m 第 36–39 行相同的 q_mix 组成。
        wts = [1 2 2 1 2]/8; A = [36e-6,220e-6,320e-6];
        parts = [wts(1)*ones(size(X,1),1)/(4*pi), wts(2)*r3_phase_pdf(INC,V,sphere), ...
            wts(3)*r3_qarea(X,V,L,A(1),'center'), wts(4)*r3_qarea(X,V,L,A(2),'mid'), ...
            wts(5)*r3_qarea(X,V,L,A(3),'outer')];
        q = sum(parts,2);
    end
end

function [sel,X,INC,V,margin] = curved_candidates(E,H,L,half)
% 任务书判据：条件连接、真实出口入窗，初始方向直线外推越出窗边 >10 nm（或非前向）。
sel = find(E(:,3)==2 & E(:,19)==1);
assert(size(unique(H(:,1:2),'rows'),1)==size(H,1),'碰撞前缀键不唯一。');
[tf,loc] = ismember(E(sel,1:2),H(:,1:2),'rows');
assert(all(tf),'条件连接缺少对应碰撞前缀。');
X = H(loc,3:5); INC = H(loc,6:8); V = E(sel,11:13);
assert(max(abs(H(loc,9)-E(sel,14)))<1e-12,'前缀弧长与碰撞记录不一致。');
d = L - X(:,3);
fwd = V(:,3) > 0;
U = X(:,1:2) + d.*V(:,1:2)./V(:,3);
margin = max(abs(U),[],2) - half;
margin(~fwd) = Inf;
end

function y = pct(x,q)
% 线性插值分位数（不依赖统计工具箱）。
x = sort(x(:)); n = numel(x);
if n==0, y = NaN; return; end
h = (n-1)*q/100 + 1; lo = floor(h); hi = min(n,lo+1);
y = x(lo) + (h-lo)*(x(hi)-x(lo));
end

function m = read_manifest(path)
txt = fileread(path);
lines = regexp(txt,'\r?\n','split');
m = containers.Map();
for i = 2:numel(lines)
    t = regexp(lines{i},'"([^"]*)","([^"]*)","([0-9A-Fa-f]{64})"','tokens','once');
    if isempty(t), continue; end
    m(strrep(t{1},'\','/')) = lower(t{3});
end
end

function h = file_sha256(path)
fid = fopen(path,'r'); assert(fid>0);
bytes = fread(fid,Inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
h = lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
end
