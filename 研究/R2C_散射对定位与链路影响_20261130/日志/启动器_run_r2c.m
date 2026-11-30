function run_r2c(mode,part)
% ASCII 启动器：进入 R2-C 研究目录并记录日志（不覆盖已有日志）。part 只用于 run 模式。
if nargin<2, part = 'all'; end
here = 'E:/UWLD/研究/R2C_散射对定位与链路影响_20261130';
logdir = fullfile(here,'日志');
if ~isfolder(logdir), mkdir(logdir); end
addpath(here);
tag = mode;
if strcmp(mode,'run'), tag = [mode '_' strrep(part,'+','_')]; end
logf = fullfile(logdir,sprintf('运行_%s.log',tag));
if isfile(logf)
    logf = fullfile(logdir,sprintf('运行_%s_%s.log',tag,char(datetime('now','Format','yyyyMMdd_HHmmss'))));
end
diary(logf);
c = onCleanup(@() diary('off'));
fprintf('START %s %s %s\n', mode, part, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic; c0 = cputime;
try
    r2c_run(mode,part);
catch e
    fprintf('ERR %s\n', e.message);
    for i = 1:numel(e.stack)
        fprintf('STK %s L%d\n', e.stack(i).name, e.stack(i).line);
    end
end
fprintf('END %s %s %s wall=%.1f s cpu=%.1f s\n', mode, part, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), toc(t0), cputime-c0);
end
