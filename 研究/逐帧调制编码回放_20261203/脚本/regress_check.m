function regress_check(tree)
% 在测试树（= 本次改动后的工作区代码）上运行与接收回放页有关的已有验收脚本：
% 随动光晕接入验收三个脚本、11-27 历史界面回归、10m 滤波保护接收回放界面验收。
% 脚本按自身位置找工程根，副本放在 <tree>/研究/... 下，工程根就是 <tree>，输出只写入副本。
here = fullfile(tree,'研究','生产光晕与真值修正方案_20261201','接入验收');
guard = fullfile(tree,'研究','10m滤波保护修复_20261128');
dirs = {here,fullfile(tree,'研究'),guard};
reset_path(tree,dirs);
assert(strcmpi(fileparts(which('uwld_app')),tree),'uwld_app 未取自 %s',tree);
assert(~contains(lower(path),lower('E:\UWLD')),'工作区代码在路径上。');
steps = {'verify_comoving_legacy','''compare'''; 'verify_comoving_integration',''; ...
    'verify_comoving_gui',''; 'verify_gui_20261127',''; 'verify_protected_receiver','''gui'''};
for k = 1:size(steps,1)
    fn = steps{k,1};
    assert(startsWith(lower(which(fn)),lower(tree)),'%s 未取自测试树副本',fn);
    try
        if isempty(steps{k,2}), out = evalc(fn); else, out = evalc([fn '(' steps{k,2} ')']); end
        lines = splitlines(strtrim(out));
        passLines = lines(startsWith(lines,["PASS","SCAN","BER","APERTURE","CALIBRATION","GUI","LEGACY"]));
        fprintf('REGRESS %s: OK | %s\n',fn,strjoin(passLines,' | '));
    catch err
        where = err.stack(find(strcmp({err.stack.name},fn),1));
        line = NaN; if ~isempty(where), line = where.line; end
        fprintf('REGRESS %s: FAIL at line %d — %s\n',fn,line,err.message);
    end
    close all force
    reset_path(tree,dirs);
end
end

function reset_path(tree,dirs)
restoredefaultpath;
addpath(tree,'-begin');
for j = 1:numel(dirs), addpath(dirs{j},'-begin'); end
clear functions %#ok<CLFUNC>
end
