function run_legacy(mode,only)
% 在临时副本中运行历史界面验收脚本，截图与输出只写入临时目录，不改动研究归档。
% mode = "after"：当前界面；"before"：改前界面副本（src_before 置于路径最前），用于区分已有失败。
% 脚本按 fileparts(fileparts(脚本目录)) 找工程根，副本放在 <临时根>/研究/<目录>/ 下；
% 临时根不含任何 .m 文件，工程代码仍从 E:\UWLD（及 before 模式下的 src_before）取。
names = ["参数分类界面验收_20261128/verify_parameter_organization.m", ...
    "接收机与BER专项_20261128/verify_ber_interface.m", ...
    "各向异性与Málaga验收_20261128/verify_ui.m", ...
    "项目整改验收_20261128/verify_repair_gui.m"];
if nargin>1, names = names(contains(names,only)); end
before = 'C:\Users\qq226\AppData\Local\Temp\aud\gui\src_before';
for name = names
    src = char(fullfile('E:\UWLD\研究',name));
    [folder,base] = fileparts(src);
    tmp = fullfile(tempdir,['uwld_legacy_' char(java.util.UUID.randomUUID().toString().substring(0,8))]);
    [~,sub] = fileparts(folder);
    dest = fullfile(tmp,'研究',sub);
    mkdir(dest);
    copyfile(src,fullfile(dest,[base '.m']));
    base = char(base);
    restoredefaultpath;
    addpath('E:\UWLD','-begin');
    if strcmp(mode,'before'), addpath(before,'-begin'); end
    addpath(dest,'-begin');
    clear functions %#ok<CLFUNC>
    expected = 'E:\UWLD'; if strcmp(mode,'before'), expected = before; end
    assert(strcmpi(fileparts(which('uwld_app')),expected));
    assert(strcmpi(fileparts(which(base)),dest),'历史脚本未从临时副本运行：%s',which(base));
    try
        evalc(base);                     % 历史脚本的 PASS 行写入命令窗口，这里只记结果
        fprintf('LEGACY %s %s: PASS\n',mode,name);
    catch err
        where = err.stack(find(strcmp({err.stack.name},base),1));
        line = NaN; if ~isempty(where), line = where.line; end
        fprintf('LEGACY %s %s: FAIL at line %d — %s\n',mode,name,line,err.message);
    end
    close all force
    rmdir(tmp,'s');
end
end
