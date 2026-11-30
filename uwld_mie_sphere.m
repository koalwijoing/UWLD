function sphere = uwld_mie_sphere(p)
% 球形颗粒的 Lorenz–Mie 级数及未偏振方向 CDF。
% 对应 Python stage2_mie/mc_transport.py 的 build_sphere；相函数单位 sr^-1。
m = complex(p.particle_n, -p.particle_k) / p.water_index;
x = pi * p.water_index * p.diameter_m / p.wavelength_m;
if ~isfinite(x) || x <= 0 || real(m) <= 0 || imag(m) > 0
    error('UWLD:MieInput', 'Mie 粒径、波长或材料折射率超出支持范围。');
end
nStop = floor(x + 4.05 * x^0.33333 + 2);
n = (1:nStop).';
orders = (0:nStop).' + 0.5;
scale = sqrt(pi * x / 2);
psi = scale * besselj(orders, x);
xi = complex(psi, -scale * bessely(orders, x));
z = m * x;
start = ceil(max(nStop, abs(z)) + max(80, 16 * abs(z)^(1/3)));
derivative = complex(zeros(nStop, 1));
value = 0;
for k = start:-1:2
    term = k / z;
    value = term - 1 / (value + term);
    if k <= nStop + 1
        derivative(k - 1) = value;
    end
end
factorA = derivative / m + n / x;
factorB = derivative * m + n / x;
an = (factorA .* psi(2:end) - psi(1:end-1)) ./ ...
    (factorA .* xi(2:end) - xi(1:end-1));
bn = (factorB .* psi(2:end) - psi(1:end-1)) ./ ...
    (factorB .* xi(2:end) - xi(1:end-1));
qsca = 2 / x^2 * sum((2*n+1) .* (abs(an).^2 + abs(bn).^2));
qext = 2 / x^2 * sum((2*n+1) .* real(an+bn));
qabs = qext-qsca;
if p.particle_k == 0 && abs(qabs) <= 1e-12
    qabs = 0;
end
if ~all(isfinite([qsca qext qabs])) || qsca <= 0 || qabs < 0 || m == 1
    error('UWLD:MieEfficiency', '当前颗粒不能给出正的 Mie 散射截面和非负的吸收截面。');
end
nLow = n(1:end-1);
adjacent = sum(nLow .* (nLow+2) ./ (nLow+1) .* real( ...
    an(1:end-1).*conj(an(2:end)) + bn(1:end-1).*conj(bn(2:end))));
interference = sum((2*n+1) ./ (n.*(n+1)) .* real(an.*conj(bn)));
g = 4 / (x^2*qsca) * (adjacent+interference);

for sampleCount = [8193 16385 32769 65537]
    mu = cos(linspace(pi, 0, sampleCount)).';
    phase = angular_density(mu,an,bn,nStop,x,qsca);
    densityMu = 2*pi*phase;
    mass = (densityMu(1:end-1)+densityMu(2:end)).*diff(mu)/2;
    cdf = [0; cumsum(mass)];
    normalization = cdf(end);
    gPhase = trapz(mu, mu.*densityMu);
    if all(isfinite([normalization, g, gPhase])) && ...
            abs(normalization-1)<=1e-4 && abs(gPhase-g)<=1e-4
        break
    end
end
if ~all(isfinite([normalization, g, gPhase])) || abs(normalization-1) > 1e-4 || abs(gPhase-g) > 1e-4
    error('UWLD:MiePhase', 'Mie 相函数积分或不对称因子偏差超过 1e-4。');
end
cdf = cdf / normalization;
[uniqueCDF, uniqueIdx] = unique(cdf, 'last');
area = pi*(p.diameter_m/2)^2;
sphere = struct('mu',mu,'phase_per_sr',phase,'cdf',cdf, ...
    'cdf_mu',mu(uniqueIdx),'unique_cdf',uniqueCDF, ...
    'cdf_density_per_sr',diff(cdf)./(2*pi*diff(mu)), ...
    'q_ext',qext,'q_sca',qsca,'q_abs',qabs,'g',g,'g_from_phase',gPhase, ...
    'c_sca_m2',qsca*area,'c_abs_m2',qabs*area, ...
    'phase_integral',normalization,'size_parameter',x);
end

function phase = angular_density(mu,an,bn,nStop,x,qsca)
current = ones(size(mu));
previous = zeros(size(mu));
s1 = complex(zeros(size(mu)));
s2 = s1;
for k = 1:nStop
    tau = k * mu .* current - (k+1) * previous;
    coefficient = (2*k+1) / (k*(k+1));
    s1 = s1 + coefficient*(an(k)*current + bn(k)*tau);
    s2 = s2 + coefficient*(bn(k)*current + an(k)*tau);
    next = ((2*k+1) * mu .* current - (k+1)*previous) / k;
    previous = current;
    current = next;
end
phase = (abs(s1).^2 + abs(s2).^2) / (2*pi*x^2*qsca);
end
