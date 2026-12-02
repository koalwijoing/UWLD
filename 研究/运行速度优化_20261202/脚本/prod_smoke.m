function prod_smoke()
% 合入后在 E:/UWLD 原位做一次冒烟回归：与改前代码（base 副本）同配置比较，force=true 但缓存写到各自目录。
root = fullfile(tempdir,'aud','speed');
baseDir = fullfile(root,'base');
prod = 'E:\UWLD';
addpath(baseDir,'-begin');
p = uwld_defaults(); p.turbulence = true; p.frames = 12; p.grid = 144; p.packets = 20000;
clear uwld_run uwld_wave uwld_scatter
assert(strcmpi(fileparts(which('uwld_wave')),baseDir));
A = uwld_run(p,[],[0 6],true);
rmpath(baseDir); addpath(prod,'-begin');
clear uwld_run uwld_wave uwld_scatter uwld_parallel_pool
assert(strcmpi(fileparts(which('uwld_wave')),prod) && strcmpi(fileparts(which('uwld_parallel_pool')),prod));
parpool('Threads');                         % 模拟会话里已有线程池的情形
B = uwld_run(p,[],[0 6],true);
same = true;
for k = 1:numel(A)
    same = same && isequaln(rmfield(A{k},{'execution','source_version'}),rmfield(B{k},{'execution','source_version'}));
end
fprintf('SMOKE production E:/UWLD vs base, levels 0 and 6, pool %d workers: identical %d\n',gcp('nocreate').NumWorkers,same);
setenv('UWLD_WORKERS','1');
C = uwld_run(p,[],0,true);
fprintf('SMOKE UWLD_WORKERS=1 forces serial path: identical to base level 0 %d\n', ...
    isequaln(rmfield(A{1},{'execution','source_version'}),rmfield(C,{'execution','source_version'})));
end
