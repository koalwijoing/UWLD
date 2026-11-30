function run_r2cp(mode)
% ASCII 启动器：进入 R2-C′ 研究目录并记录日志（不覆盖已有日志）。
here = 'E:/UWLD/研究/R2Cp_共动光晕确认_20261130';
logdir = fullfile(here,'日志');
if ~isfolder(logdir), mkdir(logdir); end
addpath(here);
logf = fullfile(logdir,sprintf('运行_%s.log',mode));
if isfile(logf)
    logf = fullfile(logdir,sprintf('运行_%s_%s.log',mode,char(datetime('now','Format','yyyyMMdd_HHmmss'))));
end
diary(logf);
c = onCleanup(@() diary('off'));
fprintf('START %s %s\n', mode, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic; c0 = cputime;
try
    r2cp_run(mode);
catch e
    fprintf('ERR %s\n', e.message);
    for i = 1:numel(e.stack)
        fprintf('STK %s L%d\n', e.stack(i).name, e.stack(i).line);
    end
end
fprintf('END %s %s wall=%.1f s cpu=%.1f s\n', mode, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), toc(t0), cputime-c0);
end
