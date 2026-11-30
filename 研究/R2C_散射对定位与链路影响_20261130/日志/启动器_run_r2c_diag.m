function run_r2c_diag()
% ASCII 启动器：R2-C 预注册诊断（B~ = B + MC 噪声）。
here = 'E:/UWLD/研究/R2C_散射对定位与链路影响_20261130';
addpath(here);
logf = fullfile(here,'日志','运行_diag.log');
diary(logf); c = onCleanup(@() diary('off'));
fprintf('START diag %s\n', char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic; c0 = cputime;
try
    r2c_diag();
catch e
    fprintf('ERR %s\n', e.message);
    for i = 1:numel(e.stack), fprintf('STK %s L%d\n', e.stack(i).name, e.stack(i).line); end
end
fprintf('END diag %s wall=%.1f s cpu=%.1f s\n', char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), toc(t0), cputime-c0);
end
