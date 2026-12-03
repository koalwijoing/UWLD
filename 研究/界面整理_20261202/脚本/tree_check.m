function tree_check(tree)
% 在一份导出的代码树上运行随动光晕接入验收的三个脚本和 11-27 历史界面回归。
% tree：T1（提交 1：HEAD + 12-01 随动光晕接入）或 T2（提交 2：再加界面整理）。
% 脚本按自身位置找工程根，副本放在 <tree>/研究/... 下，所以工程根就是 <tree>；输出只写入副本。
restoredefaultpath;
addpath(tree,'-begin');
clear functions %#ok<CLFUNC>
assert(strcmpi(fileparts(which('uwld_app')),tree),'uwld_app 未取自 %s',tree);
assert(~contains(lower(path),lower('E:\UWLD')),'工作区代码在路径上。');
here = fullfile(tree,'研究','生产光晕与真值修正方案_20261201','接入验收');
addpath(here,'-begin'); addpath(fullfile(tree,'研究'),'-begin');
[~,name] = fileparts(tree);
steps = {'verify_comoving_legacy','compare'; 'verify_comoving_integration',''; ...
    'verify_comoving_gui',''; 'verify_gui_20261127',''};
for k = 1:size(steps,1)
    fn = steps{k,1};
    assert(strcmpi(fileparts(which(fn)),fileparts(which(fn))) && startsWith(lower(which(fn)),lower(tree)), ...
        '%s 未取自代码树副本',fn);
    try
        if isempty(steps{k,2}), out = evalc(fn); else, out = evalc([fn '(''' steps{k,2} ''')']); end
        lines = splitlines(strtrim(out));
        passLines = lines(startsWith(lines,["PASS","SCAN","BER","APERTURE","CALIBRATION","GUI","LEGACY"]));
        fprintf('TREE %s %s: OK | %s\n',name,fn,strjoin(passLines,' | '));
    catch err
        where = err.stack(find(strcmp({err.stack.name},fn),1));
        line = NaN; if ~isempty(where), line = where.line; end
        fprintf('TREE %s %s: FAIL at line %d — %s\n',name,fn,line,err.message);
    end
    close all force
    restoredefaultpath; addpath(tree,'-begin'); addpath(here,'-begin'); addpath(fullfile(tree,'研究'),'-begin');
    clear functions %#ok<CLFUNC>
end
end
