function layer_check()
% 100 m 层数与网格核对（只跑波动传播，不跑散射）。深海假设参数：450 nm、束腰 50 mm、窗口 0.2 m。
% A 层数：20/40/80 层由同一组 80 个细单元分组，同种子即同一湍流实现，只差步长，可成对比较；
%   160 层用独立单元，只作统计比较。网格 288。
% B 网格：160 层，288 与 576 网格（窗口同为 0.2 m），各 6 个种子，统计比较。
% 指标：r<=25 mm、r<=50 mm 圆孔内功率占窗内总功率的比例；距窗口边 10 mm 内的功率比例（回绕指示）。
addpath('E:\UWLD');
p = uwld_defaults();
p.wavelength_m = 450e-9; p.waist_m = 0.05; p.distance_m = 100; p.window_m = 0.2;
p.turbulence = true; p.frames = 1; p.subharmonic_levels = 0; p.turbulence_spectrum = 'nikishov';
seeds = 638000:638005;
names = {'r<=25 mm','r<=50 mm','edge 10 mm'};
fprintf('NOTURB analytic Gaussian W(L)=%.4f mm: r<=25 mm %.4f, r<=50 mm %.4f\n', ...
    1e3*p.waist_m*hypot(1,p.distance_m*p.wavelength_m/(pi*p.water_index*p.waist_m^2)), ...
    1-exp(-2*0.5^2),1-exp(-2));
% ---- A: layers
layers = [20 40 80 160];
for chi = [1e-7 1e-8]
    p.chi_t = chi; p.grid = 288;
    tic;
    F = nan(numel(seeds),numel(layers),3);
    for s = 1:numel(seeds)
        for j = 1:numel(layers)
            q = p; q.wave_seed = seeds(s); q.layers = layers(j);
            F(s,j,:) = fractions(uwld_wave(q),q);
        end
    end
    fprintf('LAYERS chiT %.0e grid 288, %d seeds: %.0f s\n',chi,numel(seeds),toc);
    for m = 1:3
        v = F(:,:,m);
        d20 = abs(v(:,1)-v(:,3))./v(:,3); d40 = abs(v(:,2)-v(:,3))./v(:,3);
        fprintf(['LAYERS chiT %.0e %-10s mean 20/40/80/160 = %s; seed std = %s; ' ...
            'paired |20-80|/80 max %.2e; |40-80|/80 max %.2e\n'],chi,names{m}, ...
            mat2str(mean(v,1),5),mat2str(std(v,0,1),3),max(d20),max(d40));
    end
end
% ---- B: grid
for chi = [4e-6 1e-6 1e-7]
    p.chi_t = chi; p.layers = 160;
    for g = [288 576]
        p.grid = g;
        tic;
        F = nan(numel(seeds),3);
        for s = 1:numel(seeds)
            q = p; q.wave_seed = seeds(s);
            F(s,:) = fractions(uwld_wave(q),q);
        end
        fprintf('GRID chiT %.0e grid %d (dx %.3f mm), 160 layers, %d seeds, %.0f s: mean %s = %s; seed std %s\n', ...
            chi,g,1e3*p.window_m/g,numel(seeds),toc,strjoin(names,' / '),mat2str(mean(F,1),4),mat2str(std(F,0,1),3));
    end
end
end

function f = fractions(w,p)
n = p.grid; dx = p.window_m/n; x = ((0:n-1)-n/2)*dx; [X,Y] = meshgrid(x); R = hypot(X,Y);
frame = w.power_w(:,:,1);
total = sum(frame,'all');
f = [sum(frame(R<=0.025)),sum(frame(R<=0.05)), ...
    sum(frame(max(abs(X),abs(Y))>=p.window_m/2-0.01))]/total;
end
