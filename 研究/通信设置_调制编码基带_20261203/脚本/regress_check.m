function regress_check(tree)
% 在测试树（= 改动后的工作区代码副本）上运行已有验收脚本：随动光晕接入三项、11-27 历史界面回归、
% 10m 滤波保护界面验收，以及逐帧调制编码回放的三项核对（引擎、页签、6F 归档）。
% 脚本按自身位置找工程根，副本放在 <tree>/研究/... 下，工程根就是 <tree>，输出只写入副本。
here = fullfile(tree,'研究','生产光晕与真值修正方案_20261201','接入验收');
guard = fullfile(tree,'研究','10m滤波保护修复_20261128');
modem = fullfile(tree,'研究','逐帧调制编码回放_20261203','脚本');
out = fullfile(tree,'regress_out');
if ~isfolder(out), mkdir(out); end
dirs = {here,fullfile(tree,'研究'),guard,modem};
reset_path(tree,dirs);
assert(strcmpi(fileparts(which('uwld_app')),tree),'uwld_app 未取自 %s',tree);
assert(~contains(lower(path),lower('E:\UWLD')),'工作区代码在路径上。');
steps = {'verify_comoving_legacy','''compare'''; 'verify_comoving_integration',''; ...
    'verify_comoving_gui',''; 'verify_gui_20261127',''; 'verify_protected_receiver','''gui'''; ...
    'frame_check',sprintf('''%s'',''%s''',tree,out); 'frame_gui',sprintf('''%s'',''%s''',tree,out); ...
    'frame_gui6f',sprintf('''%s''',tree)};
for k = 1:size(steps,1)
    fn = steps{k,1};
    assert(startsWith(lower(which(fn)),lower(tree)),'%s 未取自测试树副本',fn);
    try
        if isempty(steps{k,2}), text = evalc(fn); else, text = evalc([fn '(' steps{k,2} ')']); end
        lines = splitlines(strtrim(text));
        keep = lines(startsWith(lines,["PASS","SCAN","BER","APERTURE","CALIBRATION","GUI","LEGACY", ...
            "FRAME_CHECK","FRAME_GUI","A ","B ","C ","D ","E ","G1 table","G3 table"]));
        fprintf('REGRESS %s: OK | %s\n',fn,strjoin(keep,' | '));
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
