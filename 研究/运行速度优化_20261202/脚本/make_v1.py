"""生成并行变体 v1/uwld_wave.m：把逐帧传播循环移入局部函数 frame_power，串行与线程池两条路径共用同一函数体。
只替换帧循环一段；其余源码逐字节保留。生成后打印替换前后的行数。"""
from pathlib import Path

base = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/speed/base/uwld_wave.m").read_text(encoding="utf-8")
old_loop_start = "power = zeros(n,n,framesToCompute);\nphase_capture = zeros(n,n,p.layers,numel(phase_frames),'like',power);\nfor frame = 1:framesToCompute\n"
old_loop_end = "    power(:,:,frame) = abs(u).^2*dx^2;\nend\n"
i = base.index(old_loop_start)
j = base.index(old_loop_end, i) + len(old_loop_end)
old_block = base[i:j]

new_block = """power = zeros(n,n,framesToCompute);
phase_capture = zeros(n,n,p.layers,numel(phase_frames),'like',power);
if q == 0
    lowCoeff = []; velocityDot = []; basis = [];
end
ctx = struct('t',t,'velocity',velocity,'kappaX',kappaX,'kappaY',kappaY, ...
    'halfColumns',numel(halfColumns),'start',start,'moving',moving,'p',p, ...
    'pointing',pointing,'X',X,'Y',Y,'kMedium',kMedium,'dx',dx, ...
    'halfStep',halfStep,'fullStep',fullStep,'block',block,'q',q, ...
    'lowCoeff',lowCoeff,'velocityDot',velocityDot,'basis',basis, ...
    'firstTerm',firstTerm,'lastTerm',lastTerm,'coeff',coeff,'speedIndex',speedIndex, ...
    'mirrorRows',mirrorRows,'mirrorColumns',mirrorColumns,'n',n);
pool = [];
if isempty(phase_frames)
    % 各帧只依赖同一组相位屏系数和该帧时刻，彼此独立；线程池逐帧并行，结果与串行逐位相同。
    pool = uwld_parallel_pool(framesToCompute,framesToCompute*n^2*p.layers*5e-8);
end
if isempty(pool)
    for frame = 1:framesToCompute
        capture = find(phase_frames==frame | framesToCompute==1);
        progress(0.15+0.85*(frame-1)/framesToCompute,sprintf('波动传播 %d/%d 帧',frame,framesToCompute));
        [power(:,:,frame),phases] = frame_power(frame,ctx,~isempty(capture));
        for capture_index = capture(:).'
            phase_capture(:,:,:,capture_index) = phases;
        end
    end
else
    chunk = pool.NumWorkers;
    for first = 1:chunk:framesToCompute
        frames = first:min(first+chunk-1,framesToCompute);
        progress(0.15+0.85*(first-1)/framesToCompute, ...
            sprintf('波动传播 %d/%d 帧 · %d 线程并行',first,framesToCompute,pool.NumWorkers));
        part = zeros(n,n,numel(frames));
        parfor k = 1:numel(frames)
            part(:,:,k) = frame_power(frames(k),ctx,false);
        end
        power(:,:,frames) = part;
    end
end
"""

frame_fn = """
function [power,phases] = frame_power(frame,c,keepPhases)
% 单帧分步传播。运算与运算顺序与原逐帧循环相同。
n = c.n;
p = c.p;
phases = [];
if keepPhases, phases = zeros(n,n,p.layers); end
seconds = c.t(frame);
shifts = complex(zeros(n,c.halfColumns,8));
for speed = 1:8
    shifts(:,:,speed) = exp(-1i*seconds*(c.velocity(speed,1)*c.kappaX + c.velocity(speed,2)*c.kappaY));
end
u = c.start;
if c.moving && frame>1
    u = propagate(launch(p,c.pointing(frame,:),c.X,c.Y,c.kMedium,c.dx),c.halfStep);
end
for first = 1:c.block:p.layers
    last = min(first+c.block-1,p.layers);
    if c.q > 0
        lowAtTime = c.lowCoeff(:,first:last).*exp(-1i*seconds*c.velocityDot(:,first:last));
        lowPhase = c.basis*[2*real(lowAtTime); -2*imag(lowAtTime)];
    end
    for layer = first:last
        j0 = c.firstTerm(layer);
        shifted = c.coeff(:,:,j0).*shifts(:,:,c.speedIndex(j0));
        for j = j0+1:c.lastTerm(layer)
            shifted = shifted + c.coeff(:,:,j).*shifts(:,:,c.speedIndex(j));
        end
        % 补齐二维实 FFT 的负 x 半谱。Nyquist 行列已经置零。
        fullCoefficients = [shifted, conj(shifted(c.mirrorRows,c.mirrorColumns))];
        phase = ifft2(fullCoefficients,'symmetric')*n^2;
        if c.q > 0
            phase = phase + reshape(lowPhase(:,layer-first+1),n,n);
        end
        if keepPhases, phases(:,:,layer) = phase; end
        u = u.*exp(1i*phase);
        if layer == p.layers
            u = propagate(u,c.halfStep);
        else
            u = propagate(u,c.fullStep);
        end
    end
end
power = abs(u).^2*c.dx^2;
end
"""
marker = "\nfunction out = propagate(field, transfer)\n"
assert base.count(marker) == 1
out = base[:i] + new_block + base[j:]
out = out.replace(marker, frame_fn + marker)
dst = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/speed/v1/uwld_wave.m")
dst.write_text(out, encoding="utf-8", newline="\n")  # 保留源文件的 LF 行尾
print("old loop lines", old_block.count("\n"), "| new block lines", new_block.count("\n"),
      "| frame_power lines", frame_fn.count("\n"), "| total", out.count("\n"), "vs base", base.count("\n"))
