function s = uwld_nikishov_scintillation(p)
% UWLD_NIKISHOV_SCINTILLATION  平面波弱起伏闪烁指数（Nikishov 海水折射率谱 + Rytov 积分）。
%
% 折射率起伏谱（Nikishov & Nikishov 2000, Int. J. Fluid Mech. Res. 27, 82–98；
% 常数形式与 E:/UWOC/uwoc_dynamic_turbulence/dynamic_ocean_turbulence.py 第 75–81 行一致）：
%   Φn(κ) = 0.388e-8 ε^(−1/3) χT κ^(−11/3) [1 + 2.35(κη)^(2/3)]
%           × [exp(−A_T δ) + exp(−A_S δ)/ω² − 2 exp(−A_TS δ)/ω]
%   δ = 8.284(κη)^(4/3) + 12.978(κη)²,  A_T=1.863e-2, A_S=1.9e-4, A_TS=9.41e-3,
%   η = (ν³/ε)^(1/4)，ω ∈ [−5, 0)（−5 温度主导，趋近 0 盐度主导）。
%
% 平面波弱起伏闪烁（Andrews & Phillips 形式，ξ 积分已解析完成）：
%   σ_I²(D) = 8π² k0² L ∫ κ Φn(κ) exp(−D²κ²/16) [1 − sin(a)/a] dκ,  a = Lκ²/k
%   k0 = 2π/λ（相位，与 UWOC 相位屏 2π k0² Δz Φn 一致），k = 2πn/λ（衍射）。
%   D = 0 给出点接收机 Rytov 闪烁 σ_R²；exp(−D²κ²/16) 为高斯孔径滤波近似。
%
% 输入 p：wavelength_m, distance_m, water_index, chi_t, epsilon, omega,
%         aperture_m（半径），可选 nu（运动黏度，默认 1e-6 m²/s）。
% 适用范围：弱起伏（σ_R² ≲ 0.3~1）。强起伏下该一阶 Rytov 结果仅作强度指示。
nu = 1e-6;
if isfield(p,'nu') && ~isempty(p.nu), nu = p.nu; end
validateattributes(p.omega,{'numeric'},{'scalar','real','>=',-5,'<',0},mfilename,'omega');
validateattributes(p.chi_t,{'numeric'},{'scalar','real','nonnegative'},mfilename,'chi_t');
validateattributes(p.epsilon,{'numeric'},{'scalar','real','positive'},mfilename,'epsilon');
validateattributes(p.distance_m,{'numeric'},{'scalar','real','positive'},mfilename,'distance_m');

lambda = p.wavelength_m;
L = p.distance_m;
k0 = 2*pi/lambda;
k = 2*pi*p.water_index/lambda;
eta = (nu^3/p.epsilon)^(1/4);
D = 2*p.aperture_m;

if isfield(p,'phi') && ~isempty(p.phi)
    phi = p.phi;   % 仅用于自检：例如代入 Kolmogorov 谱 0.033 C_n² κ^(−11/3)
else
    phi = @(kap) nikishov_phi(kap, p.epsilon, p.chi_t, p.omega, eta);
end
s.phi_n = phi;
s.eta_m = eta;
% 圆孔和平面波传播滤波器沿横截面旋转对称，因此只需椭圆谱的周向平均。
s.radial_average = false;
if isfield(p,'geometry')
    g = p.geometry;
    if g.projected_ratio~=1 || g.transverse_scale~=1 || g.psd_multiplier~=1
        azimuth = ((.5:127.5)/128)*(pi/2);
        angular_stretch = g.transverse_scale*hypot(g.projected_ratio*cos(azimuth),sin(azimuth));
        radial_phi = phi;
        phi = @(kap) average_phi(kap,radial_phi,angular_stretch,g.psd_multiplier);
        s.radial_average = true;
    end
end
if p.chi_t==0 && ~isfield(p,'phi')
    s.sigma_R2 = 0;
    s.sigma_I2 = 0;
else
    s.sigma_R2 = rytov_integral(phi, k0, k, L, 0);
    s.sigma_I2 = rytov_integral(phi, k0, k, L, D);
end
s.A_factor = s.sigma_I2 / max(s.sigma_R2, realmin);
% 等效 Kolmogorov C_n²：使 1.23 C_n² k0² k^(−5/6) L^(11/6) 等于 σ_R²，仅用于与常见文献量级对照
s.C_n2_equiv = s.sigma_R2 / (1.23 * k0^2 * k^(-5/6) * L^(11/6));
s.fresnel_m = sqrt(L/k);
end

function average = average_phi(kap,phi,stretch,multiplier)
average = reshape(multiplier*mean(phi(kap(:)*stretch),2),size(kap));
end

function v = nikishov_phi(kap, epsilon, chi_t, omega, eta)
AT = 1.863e-2; AS = 1.9e-4; ATS = 9.41e-3;
x = kap*eta;
delta = 8.284*x.^(4/3) + 12.978*x.^2;
bracket = exp(-AT*delta) + exp(-AS*delta)/omega^2 - 2*exp(-ATS*delta)/omega;
v = 0.388e-8 * epsilon^(-1/3) * chi_t * kap.^(-11/3) .* (1 + 2.35*x.^(2/3)) .* bracket;
end

function s2 = rytov_integral(phi, k0, k, L, D)
% 以 t = ln κ 积分，覆盖 1e-4 ~ 1e7 rad/m（Nikishov 谱在 κη≫1 后指数衰减）。
g = @(t) integrand(exp(t), phi, k, L, D);
% 断点：菲涅尔波数 √(k/L)、孔径截止 4/D，使自适应积分在各特征尺度附近加密
lo = log(1e-4); hi = log(1e7);
wp = log(sqrt(k/L));
if D > 0, wp = [wp, log(4/D)]; end
wp = sort(wp(wp > lo & wp < hi));
I = integral(g, lo, hi, 'RelTol', 1e-8, 'AbsTol', 0, 'Waypoints', wp);
s2 = 8*pi^2 * k0^2 * L * I;
end

function y = integrand(kap, phi, k, L, D)
a = L*kap.^2/k;
w = 1 - sin(a)./a;
small = a < 1e-3;
w(small) = a(small).^2/6 - a(small).^4/120;   % 避免小 a 处相消误差
% dκ = κ dt，故被积函数为 κ² Φn(κ) H(κ) w(a)
y = kap.^2 .* phi(kap) .* exp(-D^2*kap.^2/16) .* w;
end
