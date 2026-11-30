function r3c_sampler_offaxis()
% R3 v2 末段方向混合提议的偏轴单碰撞核验（只读，不做输运）。
% 调用实际 r3_multiple.m 生成方向与 q_mix，检查：
%  (a) E_q[p/q]=1（实际 Mie）；(b) Mie 前两阶散射角矩；
%  (c) 直线方窗收集比例 = 矩形立体角/(4π)（任务书四角容斥公式，任意碰撞位置）；
%  (d) 轴上半径 3 mm / 0.55 mm 圆孔比例 = (1-d/sqrt(d^2+R^2))/2。
% 目标函数 (c)(d) 取各向同性相函数 1/(4π)，与提议 q_mix 无关，因而有辨别力。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
r3dir = fullfile(research,'动态散射_R3_估计器验证');
stage6 = fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
dep = fullfile(research,'动态散射估计器与应用验收_20261129');
series = fullfile(research,'阶段四配对功率矩独立验收_20261130');
addpath(r3dir,dep,series,stage6);
p = u4_setup(dep);
L = p.distance_m; half = p.window_m/2;
sphere = uwld_scatter_phase(p);
inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
fprintf('R3S WHICH r3_multiple -> %s\n', which('r3_multiple'));
muRef = 0.5*sum(diff(sphere.unique_cdf).*(sphere.cdf_mu(1:end-1)+sphere.cdf_mu(2:end)));
mu2Ref = sum(diff(sphere.unique_cdf).*(sphere.cdf_mu(1:end-1).^2+ ...
    sphere.cdf_mu(1:end-1).*sphere.cdf_mu(2:end)+sphere.cdf_mu(2:end).^2))/3;
rs = RandStream('mrg32k3a','Seed',20261130); rs.Substream = 7;   % 与既有核验不同的随机流
m = 100000; K = 8;
pos2 = [0 0; 5e-3 -3e-3; 11e-3 11e-3; 20e-3 0];
depths = [0.002 0.01 0.1 0.6];
rows = zeros(0,15);
labels = ["iso","fwd"];
for ip = 1:size(pos2,1)
    for d = depths
        for incType = 1:2
            x = repmat([pos2(ip,:), L-d], m, 1);
            if incType == 1
                inc = randn(rs,m,3);
            else
                inc = [0.05*randn(rs,m,2), ones(m,1)];
            end
            inc = inc./sqrt(sum(inc.^2,2));
            u = rand(rs,m,K,3);
            [v,pdf,q] = r3_multiple(sphere,inversePhase,x,inc,u,p);
            X = repmat(x,K,1); INC = repmat(inc,K,1);
            mu = sum(v.*INC,2);
            vz = v(:,3); ok = vz > 0;
            U = nan(size(v,1),2);
            U(ok,:) = X(ok,1:2) + d.*v(ok,1:2)./vz(ok);
            inWin = ok & all(abs(U) < half,2);
            r2 = sum(U.^2,2);
            w = pdf./q;
            fWin = (1/(4*pi))*inWin./q;
            % 每批 8 个方向取平均，按独立批求标准误
            bm = @(z) mean(reshape(z,m,K),2);
            stats = @(z) [mean(bm(z)), std(bm(z))/sqrt(m)];
            s0 = stats(w); s1 = stats(w.*mu); s2 = stats(w.*mu.^2); sw = stats(fWin);
            refWin = rect_fraction(pos2(ip,1),pos2(ip,2),d,half);
            if all(pos2(ip,:)==0)
                f3 = (1/(4*pi))*(ok & r2<=0.003^2)./q; f5 = (1/(4*pi))*(ok & r2<=0.00055^2)./q;
                s3 = stats(f3); s5 = stats(f5);
                ref3 = (1-d/sqrt(d^2+0.003^2))/2; ref5 = (1-d/sqrt(d^2+0.00055^2))/2;
            else
                s3 = [NaN NaN]; s5 = [NaN NaN]; ref3 = NaN; ref5 = NaN;
            end
            rows(end+1,:) = [pos2(ip,:)*1e3, d, incType, s0, s1(1)/muRef, s2(1)/mu2Ref, ...
                sw(1)/refWin, sw(2)/refWin, s3(1)/ref3, s3(2)/ref3, s5(1)/ref5, s5(2)/ref5, min(q)]; %#ok<AGROW>
            fprintf(['R3S x=%5.1fmm y=%5.1fmm d=%.3fm inc=%s  E[p/q]=%.5f±%.5f  mu/ref=%.5f mu2/ref=%.5f  ' ...
                'win/ref=%.5f±%.5f  c3/ref=%.5f±%.5f  c055/ref=%.5f±%.5f  minq=%.4e\n'], ...
                pos2(ip,1)*1e3,pos2(ip,2)*1e3,d,char(labels(incType)),s0(1),s0(2),s1(1)/muRef,s2(1)/mu2Ref, ...
                sw(1)/refWin,sw(2)/refWin,s3(1)/ref3,s3(2)/ref3,s5(1)/ref5,s5(2)/ref5,min(q));
        end
    end
end
T = array2table(rows,'VariableNames',{'x_mm','y_mm','depth_m','inc_type','mass','mass_se', ...
    'mu_over_ref','mu2_over_ref','win_over_ref','win_se_rel','c3_over_ref','c3_se_rel', ...
    'c055_over_ref','c055_se_rel','min_qmix'});
writetable(T,fullfile(here,'偏轴单碰撞核验.csv'),'Encoding','UTF-8');
zMass = (T.mass-1)./T.mass_se; zWin = (T.win_over_ref-1)./T.win_se_rel;
z3 = (T.c3_over_ref-1)./T.c3_se_rel; z5 = (T.c055_over_ref-1)./T.c055_se_rel;
fprintf('R3S SUMMARY configs=%d max|z_mass|=%.2f max|z_win|=%.2f max|z_c3|=%.2f max|z_c055|=%.2f min_qmix=%.4e floor=%.4e\n', ...
    height(T),max(abs(zMass)),max(abs(zWin)),max(abs(z3),[],'omitnan'),max(abs(z5),[],'omitnan'),min(T.min_qmix),(1/8)/(4*pi));
fprintf('R3S DONE\n');
end

function f = rect_fraction(xc,yc,d,half)
% 碰撞投影 (xc,yc)、到接收面距离 d 时，方窗 [-half,half)^2 的立体角/(4π)。
F = @(x,y) atan2(x.*y, d*sqrt(x.^2+y.^2+d^2));
x0 = -half-xc; x1 = half-xc; y0 = -half-yc; y1 = half-yc;
f = (F(x1,y1)-F(x0,y1)-F(x1,y0)+F(x0,y0))/(4*pi);
end
