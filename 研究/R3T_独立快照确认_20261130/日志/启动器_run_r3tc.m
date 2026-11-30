function run_r3tc(stage)
% ASCII 启动器：进入 R3-T 独立快照确认目录并记录日志（不覆盖已有日志）。
here = 'E:/UWLD/研究/R3T_独立快照确认_20261130';
logdir = fullfile(here,'日志');
if ~isfolder(logdir), mkdir(logdir); end
addpath(here);
logf = fullfile(logdir,sprintf('运行_stage%d.log',stage));
if isfile(logf)
    logf = fullfile(logdir,sprintf('运行_stage%d_%s.log',stage,char(datetime('now','Format','yyyyMMdd_HHmmss'))));
end
diary(logf);
c = onCleanup(@() diary('off'));
fprintf('START stage %d %s\n', stage, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic; c0 = cputime;
try
    r3tc_run(stage);
catch e
    fprintf('ERR %s\n', e.message);
    for i = 1:numel(e.stack)
        fprintf('STK %s L%d\n', e.stack(i).name, e.stack(i).line);
    end
end
fprintf('END stage %d %s wall=%.1f s cpu=%.1f s\n', stage, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), toc(t0), cputime-c0);
end
