function run_audit(fn)
% ASCII 启动器：进入生产相机口径审计目录，记录日志（不覆盖已有日志），运行 fn。
here = 'E:/UWLD/研究/生产相机口径审计_20261130';
logdir = fullfile(here,'日志');
if ~isfolder(logdir), mkdir(logdir); end
addpath(here);
logf = fullfile(logdir,sprintf('运行_%s.log',fn));
if isfile(logf)
    logf = fullfile(logdir,sprintf('运行_%s_%s.log',fn,char(datetime('now','Format','yyyyMMdd_HHmmss'))));
end
diary(logf);
c = onCleanup(@() diary('off'));
fprintf('START %s %s\n',fn,char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic;
try
    feval(fn);
catch e
    fprintf('ERR %s\n',e.message);
    for i = 1:numel(e.stack)
        fprintf('STK %s L%d\n',e.stack(i).name,e.stack(i).line);
    end
end
fprintf('END %s %s wall=%.1f s\n',fn,char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')),toc(t0));
end
