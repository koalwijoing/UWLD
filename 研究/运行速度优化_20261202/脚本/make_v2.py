"""生成并行变体 v2/uwld_scatter.m：NEE 打分的块在线程池中并行；随机数仍在客户端按块顺序抽取，
各块的累加在客户端按块顺序进行，因此与串行逐位相同。无线程池时走原代码（逐字节保留）。"""
from pathlib import Path

src = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/speed/base/uwld_scatter.m").read_text(encoding="utf-8")


def sub(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:60], src.count(old))
    src = src.replace(old, new)


# 1) 估计耗时并取线程池（只在 NEE 打分时使用）
sub("inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');\n",
    "inversePhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');\n"
    "pool = [];\n"
    "if p.nee\n"
    "    % NEE 打分按块独立；粗估串行耗时（秒）决定是否新建线程池，已有线程池时直接使用。\n"
    "    pool = uwld_parallel_pool(Inf,p.mc_count*p.packets*max(1,p.scattering*p.distance_m)*p.directions*4e-7);\n"
    "end\n")
# 2) 把线程池传给 traceSeed 与 scoreEvents
sub("traceSeed(p,seed,edges,radii,sphere,inversePhase,report);",
    "traceSeed(p,seed,edges,radii,sphere,inversePhase,report,pool);")
sub("function [map,circle,ledger,arrivals] = traceSeed(p,seed,edges,radii,sphere,inversePhase,report)",
    "function [map,circle,ledger,arrivals] = traceSeed(p,seed,edges,radii,sphere,inversePhase,report,pool)")
sub("            fovCos,packetPower,sphere,inversePhase,neeRng,neeReport);",
    "            fovCos,packetPower,sphere,inversePhase,neeRng,neeReport,pool);")
sub("function [map,history,hits] = scoreEvents(position,incident,path,p,edges,fovCos,packetPower,sphere,inversePhase,rng,report)",
    "function [map,history,hits] = scoreEvents(position,incident,path,p,edges,fovCos,packetPower,sphere,inversePhase,rng,report,pool)")
# 3) 原逐块循环保留为串行分支；新增并行分支
loop_start = "lastReport = tic;\nfor first = 1:block:m\n"
loop_end = "    hits = hits+nnz(value>0);\nend\nmap = reshape(vector,p.grid,p.grid);\nend\n"
i = src.index(loop_start)
j = src.index(loop_end, i) + len(loop_end)
orig = src[i:j - len("map = reshape(vector,p.grid,p.grid);\nend\n")]
serial = "".join("    " + l if l else l for l in orig.splitlines(keepends=True))
parallel_branch = """else
    % 并行分支：随机数按块顺序在此抽取；各块在线程池中独立计算；结果按块顺序累加。
    C = struct('k',k,'fovCos',fovCos,'edges',edges,'grid',p.grid,'pSize',pSize, ...
        'muBinEdges',muBinEdges,'density',sphere.cdf_density_per_sr,'extinction',extinction, ...
        'inversePhase',inversePhase);
    starts = 1:block:m;
    perGroup = 4*pool.NumWorkers;
    lastReport = tic;
    for g = 1:perGroup:numel(starts)
        group = starts(g:min(g+perGroup-1,numel(starts)));
        if toc(lastReport) > 1
            report((group(1)-1)/m);
            lastReport = tic;
        end
        B = cell(numel(group),1);
        for b = 1:numel(group)
            event = (group(b):min(group(b)+block-1,m)).';
            B{b} = struct('event',event,'u',rand(rng,numel(event)*k,3),'delta',delta(event), ...
                'axis',axis(event,:),'basis',basis(event,:),'side',side(event,:),'beta',beta(event), ...
                'omega',omega(event),'inside',inside(event),'eventPower',eventPower(event), ...
                'position',position(event,:),'incident',incident(event,:),'e',e(event));
        end
        acc = cell(numel(group),1);
        part = cell(numel(group),1);
        found = zeros(numel(group),1);
        parfor b = 1:numel(group)
            [acc{b},part{b},found(b)] = scoreBlock(B{b},C);
        end
        for b = 1:numel(group)
            if isempty(acc{b})
                continue
            end
            vector = vector+acc{b};
            history(B{b}.event) = part{b};
            hits = hits+found(b);
        end
    end
end
map = reshape(vector,p.grid,p.grid);
end

function [acc,part,found] = scoreBlock(B,C)
% 一个块的 NEE 打分；运算与串行分支相同，只把全局事件下标换成块内下标。
k = C.k;
nEvent = numel(B.delta);
id = repmat((1:nEvent).',k,1);
u = B.u;
capDelta = B.delta(id).*u(:,1);
direction = rotateInBasis(B.axis(id,:),B.basis(id,:),B.side(id,:),1-capDelta, ...
    2*pi*u(:,2),sqrt(capDelta.*max(0,2-capDelta)));
physical = u(:,3) < B.beta(id);
direction(physical,:) = rotate(B.incident(id(physical),:), ...
    C.inversePhase(u(physical,1)),2*pi*u(physical,2));
accepted = direction(:,3) >= C.fovCos;
id = id(accepted);
direction = direction(accepted,:);
lastLength = B.e(id)./direction(:,3);
projected = B.position(id,1:2)+lastLength.*direction(:,1:2);
valid = withinBox(projected,C.edges);
id = id(valid);
direction = direction(valid,:);
lastLength = lastLength(valid);
projected = projected(valid,:);
acc = [];
part = [];
found = 0;
if isempty(id)
    return
end
cosine = sum(B.incident(id,:).*direction,2);
bin = discretize(cosine,C.muBinEdges);
phase = C.density(bin);
% 已落入窗口的方向在锥内，留浮点舍入余量。
inCone = B.inside(id) | sum(B.axis(id,:).*direction,2) >= 1-B.delta(id)-32*eps;
proposal = (1-B.beta(id)).*inCone./B.omega(id)+B.beta(id).*phase;
if any(proposal <= 0)
    error('UWLD:ScatterProposal','窗口内的 NEE 方向缺少有效提议密度。');
end
value = B.eventPower(id).*(phase./proposal).*exp(-C.extinction*lastLength);
index = bins(projected(:,1),projected(:,2),C.edges,C.grid);
acc = accumarray(index,value,[C.pSize 1]);
part = accumarray(id,value,[nEvent 1]);
found = nnz(value>0);
end
"""
new = ("% 块数少于线程数的两倍时并行开销大于收益，走串行分支。\n"
       "if isempty(pool) || ceil(m/block) < 2*pool.NumWorkers\n") + serial + parallel_branch
src = src[:i] + new + src[j:]
dst = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/speed/v2/uwld_scatter.m")
dst.parent.mkdir(exist_ok=True)
dst.write_text(src, encoding="utf-8", newline="\n")  # 保留源文件的 LF 行尾
print("v2 lines", src.count("\n"))
