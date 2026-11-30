function phase = uwld_scatter_phase(p)
% 构造与逆 CDF 实际采样一致的方向密度。粒径表是直径及数目权重。
d = uwld_defaults();
names = {'phase_kind','petzold_table','particle_distribution','bubble_fraction','bubble_diameter_m','bubble_n'};
for i = 1:numel(names)
    name = names{i};
    if ~isfield(p,name), p.(name) = d.(name); end
end
kind = validatestring(p.phase_kind,{'mie','measured','petzold'});
validateattributes(p.bubble_fraction,{'numeric'},{'real','scalar','finite','>=',0,'<=',1});
if ~strcmp(kind,'mie')
    table = p.petzold_table;
    if strcmp(kind,'petzold')
        file = fullfile(fileparts(mfilename('fullpath')),'参数','petzold_average_particle.csv');
        table = readmatrix(file);
        % 原表从 0.1° 开始。对更小角度采用首点常值延拓。
        table = [0 table(1,2);table];
    end
    validateattributes(table,{'numeric'},{'real','finite','nonnegative','2d','ncols',2});
    assert(size(table,1)>=3 && table(1,1)==0 && table(end,1)==180 && ...
        all(diff(table(:,1))>0) && any(table(:,2)>0), ...
        'UWLD:PhaseTable','实测相函数须在 0–180° 连续覆盖，列为散射角和 sr⁻¹ 密度。');
    % 插入共用的角度网格，细分后再归一化。
    mu = cos(linspace(pi,0,8193)).';
    density = interp1(flipud(cosd(table(:,1))),flipud(table(:,2)),mu,'linear');
    phase = finish_phase(mu,density);
    phase.c_sca_m2 = NaN;
    phase.c_abs_m2 = NaN;
elseif isempty(p.particle_distribution)
    phase = uwld_mie_sphere(p);
else
    particles = p.particle_distribution;
    validateattributes(particles,{'numeric'},{'real','finite','nonnegative','2d','ncols',2});
    assert(all(particles(:,1)>0) && any(particles(:,2)>0), ...
        'UWLD:ParticleDistribution','粒径表须给出正直径与至少一个正数目权重。');
    number_weight = particles(:,2)/sum(particles(:,2));
    cross_section = 0;
    absorption = 0;
    mu = cos(linspace(pi,0,8193)).';
    density = zeros(size(mu));
    for i = 1:size(particles,1)
        p.diameter_m = particles(i,1);
        sphere = uwld_mie_sphere(p);
        contribution = number_weight(i)*sphere.c_sca_m2;
        if numel(sphere.mu)>numel(mu)
            density = interp1(mu,density,sphere.mu,'linear');
            mu = sphere.mu;
        end
        density = density+contribution*evaluate(sphere,mu);
        cross_section = cross_section+contribution;
        absorption = absorption+number_weight(i)*sphere.c_abs_m2;
    end
    phase = finish_phase(mu,density);
    phase.c_sca_m2 = cross_section;
    phase.c_abs_m2 = absorption;
end
if p.bubble_fraction>0
    % fraction 按散射系数 b 的份额输入，不是气泡体积分数。
    bubble = p;
    bubble.diameter_m = p.bubble_diameter_m;
    bubble.particle_n = p.bubble_n;
    bubble.particle_k = 0;
    bubble_phase = uwld_mie_sphere(bubble);
    fraction = p.bubble_fraction;
    mu = phase.mu;
    if numel(bubble_phase.mu)>numel(mu), mu = bubble_phase.mu; end
    density = (1-fraction)*evaluate(phase,mu)+fraction*evaluate(bubble_phase,mu);
    mixed = finish_phase(mu,density);
    mixed.c_sca_m2 = phase.c_sca_m2;
    mixed.c_abs_m2 = phase.c_abs_m2;
    mixed.bubble_scattering_fraction = fraction;
    phase = mixed;
end
phase.model = kind;
end

function density = evaluate(phase,mu)
density = phase.phase_per_sr;
if ~isequal(phase.mu,mu), density = interp1(phase.mu,density,mu,'linear'); end
end

function phase = finish_phase(mu,density)
mass = pi*diff(mu).*(density(1:end-1)+density(2:end));
area = sum(mass);
assert(isfinite(area) && area>0,'UWLD:PhaseArea','方向概率积分无效。');
cdf = [0;cumsum(mass)/area];
cdf(end) = 1;
[unique_cdf,k] = unique(cdf,'last');
phase = struct('mu',mu,'phase_per_sr',density/area,'cdf',cdf, ...
    'unique_cdf',unique_cdf,'cdf_mu',mu(k),'cdf_density_per_sr', ...
    diff(cdf)./(2*pi*diff(mu)),'g',2*pi*trapz(mu,mu.*density/area), ...
    'phase_integral',1);
end
