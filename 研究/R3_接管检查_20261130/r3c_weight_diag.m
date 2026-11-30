function r3c_weight_diag()
% R3 v2 与 legacy 的逐事件权重分解（只读）：定位配对差的重尾来源。
% 对每个接收事件复算发射分层权重 wl、末段因子 (p/q)e^{-(a+b)ℓ}/K，
% 由归档功率反推续行似然比累积 iw。legacy 的 iw 应恒为 1（公式自检）。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
r3dir = fullfile(research,'动态散射_R3_估计器验证');
stage6 = fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
dep = fullfile(research,'动态散射估计器与应用验收_20261129');
series = fullfile(research,'阶段四配对功率矩独立验收_20261130');
addpath(r3dir,dep,series,stage6);
cfg = jsondecode(fileread(fullfile(stage6,'冻结协议.json')));
p = u4_setup(dep);
L = p.distance_m; half = p.window_m/2; K = cfg.base_K; N = cfg.parents_per_group;
packet = p.input_w/N; a = p.absorption; b = p.scattering*p.mie; cext = p.absorption+p.scattering;
radii = [p.main_radius_m, p.comparison_radius_m];
sphere = uwld_scatter_phase(p);
pdfTab = diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
designs = {'legacy',fullfile(stage6,'原始'),'legacy_638000_001_%d.mat'; ...
           'r3v2',fullfile(r3dir,'原始'),'r3v2_78db505fe7d5507e_638000_001_%d.mat'};
seeds = cfg.mc_seeds(:).';
summary = table(); top = table(); byOrder = table();
score = struct();
for k = 1:size(designs,1)
    name = designs{k,1};
    score.(name) = zeros(N,3,numel(seeds));
    for g = 1:numel(seeds)
        mc = seeds(g);
        S = load(fullfile(designs{k,2},sprintf(designs{k,3},mc)),'events','history','score_w');
        E = S.events; H = S.history;
        score.(name)(:,:,g) = S.score_w(:,1:3);
        rs = RandStream('mrg32k3a','Seed',mc); rs.Substream = 2;
        [~,wl] = ds_first_flight(rand(rs,N,1),b,L);
        cond = E(:,3)==2; ord = E(:,2); par = E(:,1);
        iw = nan(size(E,1),1); term = nan(size(E,1),1); pq = nan(size(E,1),1);
        % 条件连接
        ic = find(cond);
        [tf,loc] = ismember(E(ic,1:2),H(:,1:2),'rows'); assert(all(tf));
        X = H(loc,3:5); INC = H(loc,6:8); V = E(ic,11:13);
        mu = min(1,max(-1,sum(V.*INC,2)));
        pdf = pdfTab(discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]));
        if name=="legacy"
            q = legacy_q(X,V,pdf);
        else
            wts = [1 2 2 1 2]/8; A = [36e-6,220e-6,320e-6];
            q = wts(1)/(4*pi) + wts(2)*pdf + wts(3)*r3_qarea(X,V,L,A(1),'center') + ...
                wts(4)*r3_qarea(X,V,L,A(2),'mid') + wts(5)*r3_qarea(X,V,L,A(3),'outer');
        end
        pq(ic) = pdf./q;
        term(ic) = pq(ic).*exp(-cext*E(ic,15))/K;
        base = packet*wl(par(ic)).*exp(-a*E(ic,14));
        iw(ic) = E(ic,18)./(base.*term(ic));
        % 普通命中：功率 = packet*wl*exp(-a*s)*iw
        io = find(~cond);
        iw(io) = E(io,18)./(packet*wl(par(io)).*exp(-a*E(io,16)));
        if name=="legacy"
            fprintf('R3W SELFCHECK legacy mc=%d max|iw-1|=%.3g (cond %d, ordinary %d)\n', ...
                mc,max(abs(iw-1)),numel(ic),numel(io));
        end
        in3 = E(:,20)==1; inW = E(:,19)==1;
        for o = 1:max(ord)
            sel = ord==o & inW;
            if ~any(sel), continue; end
            byOrder = [byOrder; table(string(name),mc,o,nnz(sel),sum(E(sel,18)),median(iw(sel)),max(iw(sel)), ...
                sum(E(sel & in3,18)),max([iw(sel & in3);NaN]), ...
                'VariableNames',{'design','mc','order','events_window','W_window','iw_median','iw_max','W_3mm','iw_max_3mm'})]; %#ok<AGROW>
        end
        % 每父包对 3 mm、全窗的最大单事件功率及其 iw、阶次、末段 p/q
        for reg = 1:2
            col = 19 + (reg==1);    % reg 1 -> 3 mm (列 20)，reg 2 -> 全窗 (列 19)
            sel = find(E(:,col)==1);
            [~,ord_] = sort(E(sel,18),'descend');
            pick = sel(ord_(1:min(5,numel(ord_))));
            for e = pick(:).'
                top = [top; table(string(name),mc,string(ternary(reg==1,'3mm','window')),E(e,1),E(e,2),E(e,3),E(e,18), ...
                    iw(e),pq(e),E(e,15),E(e,16), ...
                    'VariableNames',{'design','mc','region','parent','order','branch','power_W','iw','p_over_q','leg_m','total_arc_m'})]; %#ok<AGROW>
            end
        end
        summary = [summary; table(string(name),mc,size(E,1),nnz(cond),max(iw),median(iw), ...
            sum(E(in3,18)),sum(E(in3 & iw>3,18))/max(sum(E(in3,18)),realmin), ...
            sum(E(inW,18)),sum(E(inW & iw>3,18))/max(sum(E(inW,18)),realmin), ...
            'VariableNames',{'design','mc','events','conditional','iw_max','iw_median','W_3mm','share_3mm_iw_gt3', ...
            'W_window','share_window_iw_gt3'})]; %#ok<AGROW>
    end
end
writetable(summary,fullfile(here,'权重分解_汇总.csv'),'Encoding','UTF-8');
writetable(byOrder,fullfile(here,'权重分解_按阶次.csv'),'Encoding','UTF-8');
writetable(top,fullfile(here,'权重分解_最大事件.csv'),'Encoding','UTF-8');
disp(summary);
% 配对差的父包分解：最大的 10 个 |d_i|
for reg = 1:3
    d = score.r3v2(:,reg,:) - score.legacy(:,reg,:);
    d = d(:); la = score.legacy(:,reg,:); la = la(:); rb = score.r3v2(:,reg,:); rb = rb(:);
    [~,ix] = sort(d.^2,'descend');
    share = cumsum(d(ix).^2)/sum(d.^2);
    gidx = floor((ix(1:10)-1)/N)+1; pidx = mod(ix(1:10)-1,N)+1;
    fprintf('R3W PAIRDIFF region=%d top1_share=%.3f top10_share=%.3f\n',reg,share(1),share(10));
    for t = 1:5
        fprintf('R3W   rank%d mc=%d parent=%d legacy=%.4g W r3v2=%.4g W diff=%.4g W\n', ...
            t,seeds(gidx(t)),pidx(t),la(ix(t)),rb(ix(t)),d(ix(t)));
    end
end
disp(top(1:min(40,height(top)),:));
fprintf('R3W DONE\n');

    function q = legacy_q(X,V,pdf)
        target = [-X(:,1:2), L-X(:,3)];
        dist = vecnorm(target,2,2); ax = target./dist;
        coneR = [sqrt(2)*half, radii];
        delta = 2*ones(size(X,1),3);
        outsideC = dist>coneR;
        frac = min(1,(coneR./dist).^2);
        delta(outsideC) = frac(outsideC)./(1+sqrt(1-frac(outsideC)));
        mix = [.20,.36,.36,.08];
        inside = sum(V.*ax,2) >= 1-delta | delta==2;
        q = mix(1)*pdf + sum(mix(2:4).*inside./(2*pi*delta),2);
    end
end

function y = ternary(c,a,b)
if c, y = a; else, y = b; end
end
