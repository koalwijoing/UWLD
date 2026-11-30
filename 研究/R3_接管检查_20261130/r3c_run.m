function r3c_run(part)
% 复算入口（在本目录内调用）：r3c_run('bent') / r3c_run('sampler') / r3c_run('weight')
% 统计部分用分析 venv：python r3c_power_stats.py；python r3c_l2_decomp.py
here = fileparts(mfilename('fullpath'));
logdir = fullfile(here,'日志');
if ~isfolder(logdir), mkdir(logdir); end
addpath(here);
switch part
    case 'bent',    logf = fullfile(logdir,'弯曲路径回归.log');   fn = @r3c_bent_regression;
    case 'sampler', logf = fullfile(logdir,'偏轴单碰撞核验.log'); fn = @r3c_sampler_offaxis;
    case 'weight',  logf = fullfile(logdir,'权重分解.log');       fn = @r3c_weight_diag;
    otherwise, error('未知部分：%s', part);
end
if isfile(logf), delete(logf); end
diary(logf); c = onCleanup(@() diary('off'));
fprintf('START %s %s\n', part, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
t0 = tic; c0 = cputime;
fn();
fprintf('END %s %s wall=%.1f s cpu=%.1f s\n', part, char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')), toc(t0), cputime-c0);
end
