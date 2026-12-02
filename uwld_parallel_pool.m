function pool = uwld_parallel_pool(tasks,serialSeconds)
%UWLD_PARALLEL_POOL 为互相独立的计算任务返回线程池；不值得并行时返回 []（串行）。
%   tasks：可并行的独立任务数（帧数或散射种子数）；serialSeconds：串行耗时的粗估（秒）。
%   已有线程池时直接使用；没有时，只有估计耗时超过 15 s 才新建（新建约 5 s，会话内保留复用）。
%   环境变量 UWLD_WORKERS 可覆盖：0 或 1 为串行，大于 1 为线程数（借鉴老师软件的 UOC_WORKERS）。
%   线程池里每个任务的运算与串行相同，结果逐位一致。
pool = [];
if tasks < 2 || ~isempty(getCurrentTaskSafe()), return; end
setting = strtrim(getenv('UWLD_WORKERS'));
requested = [];
if ~isempty(setting)
    requested = str2double(setting);
    if ~isfinite(requested) || requested <= 1, return; end
    requested = round(requested);
end
persistent available
if isempty(available)
    available = license('test','Distrib_Computing_Toolbox') && ~isempty(ver('parallel'));
end
if ~available, return; end
pool = gcp('nocreate');
if ~isempty(pool) && ~isa(pool,'parallel.ThreadPool')
    pool = [];                 % 进程池需要逐个复制输入，不在这里使用
    return
end
if isempty(pool)
    if isempty(requested) && serialSeconds < 15, return; end
    try
        if isempty(requested)
            pool = parpool('Threads');
        else
            pool = parpool('Threads',requested);
        end
    catch
        pool = [];
    end
end
end

function task = getCurrentTaskSafe()
% 已在并行工作线程内时不再嵌套开池。
try
    task = getCurrentTask();
catch
    task = [];
end
end
