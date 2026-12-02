function gpu_probe()
% 只做测量：原版波动传播在 GPU 上运行（同一算法，数组放 GPU）能快多少、与 CPU 结果差多少。
% 不改任何文件；GPU 版只在本函数内用于估计，不作为候选实现。
root = fullfile(tempdir,'aud','speed');
addpath(fullfile(root,'base'),'-begin');
g = gpuDevice; fprintf('GPU %s %.1f GB free\n',g.Name,g.AvailableMemory/1e9);
p = uwld_defaults();
p.distance_m = 100; p.wavelength_m = 450e-9; p.waist_m = 0.05; p.window_m = 0.2; p.grid = 288;
p.absorption = 0.04; p.scattering = 0.01; p.turbulence = true; p.frames = 12; p.subharmonic_levels = 6;
t = tic; ref = uwld_wave(p); tc = toc(t);
fprintf('GPU cpu reference %d frames: %.2f s\n',p.frames,tc);
% 复制一帧传播主循环的代价：160 层 × (ifft2 实对称 + 复指数 + fft2/ifft2)
n = p.grid;
coeff = complex(randn(n,n/2+1,'gpuArray'),randn(n,n/2+1,'gpuArray'));
u = complex(randn(n,'gpuArray'),randn(n,'gpuArray'));
H = exp(1i*randn(n,'gpuArray'));
mirrorRows = [1, n:-1:2]; mirrorColumns = n/2:-1:2;
wait(g); t = tic;
for frame = 1:p.frames
    for layer = 1:160
        full = [coeff, conj(coeff(mirrorRows,mirrorColumns))];
        phase = ifft2(full,'symmetric')*n^2;
        u = u.*exp(1i*phase);
        u = ifft2(fft2(u).*H);
    end
end
wait(g); tg = toc(t);
fprintf('GPU same per-layer work on GPU, %d frames: %.2f s (cpu %.2f s, x%.1f)\n',p.frames,tg,tc,tc/tg);
% 同一运算 CPU 与 GPU 的结果差（一层）
cc = gather(coeff); uu = gather(u); HH = gather(H);
fc = [cc, conj(cc(mirrorRows,mirrorColumns))]; pc = ifft2(fc,'symmetric')*n^2; oc = ifft2(fft2(uu.*exp(1i*pc)).*HH);
fg = [coeff, conj(coeff(mirrorRows,mirrorColumns))]; pg = ifft2(fg,'symmetric')*n^2; og = gather(ifft2(fft2(u.*exp(1i*pg)).*H));
fprintf('GPU one-layer CPU vs GPU: max |diff|/max|value| = %.3e; bitwise equal %d\n', ...
    max(abs(oc-og),[],'all')/max(abs(oc),[],'all'),isequal(oc,og));
end
