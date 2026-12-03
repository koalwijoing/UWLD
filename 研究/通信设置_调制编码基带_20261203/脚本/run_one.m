function run_one(tree,name,varargin)
% 在测试树中单独运行一个验收脚本，打印完整错误报告（regress_check 只给出调用处行号）。
% tree 的顶层 .m 是被测代码；脚本副本按自身位置找工程根，输出只写入副本。
here = fullfile(tree,'研究','生产光晕与真值修正方案_20261201','接入验收');
guard = fullfile(tree,'研究','10m滤波保护修复_20261128');
modem = fullfile(tree,'研究','逐帧调制编码回放_20261203','脚本');
addpath(tree,'-begin');
for d = {here,fullfile(tree,'研究'),guard,modem}, addpath(d{1},'-begin'); end
assert(strcmpi(fileparts(which('uwld_app')),tree),'uwld_app 未取自 %s',tree);
assert(startsWith(lower(which(name)),lower(tree)),'%s 未取自测试树副本',name);
fprintf('RUN_ONE %s in %s\n',name,tree);
try
    feval(name,varargin{:});
    fprintf('RUN_ONE %s: OK\n',name);
catch err
    fprintf('RUN_ONE %s: FAIL\n%s\n',name,err.getReport('extended','hyperlinks','off'));
end
end
