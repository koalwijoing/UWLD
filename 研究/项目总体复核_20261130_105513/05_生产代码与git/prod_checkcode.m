function prod_checkcode(outDir)
% 对 E:/UWLD 根目录全部 *.m 运行 checkcode（-struct：message/fix/line/column），
% 按消息文本粗分 syntax_error / lint；只读不改文件。
if nargin<1, outDir = pwd; end
root = 'E:\UWLD';
files = dir(fullfile(root,'*.m'));
n = numel(files);
rows = struct('file',{},'line',{},'column_start',{},'fixable',{},'severity',{},'message',{});
for k = 1:n
    p = fullfile(root,files(k).name);
    try
        info = checkcode(p,'-struct');
        for j = 1:numel(info)
            m = string(info(j).message);
            sev = "lint";
            pats = ["解析错误","无法识别","未定义","不匹配","不平衡","意外的","缺少","多余的","语法","非法","不支持使用","终止","引用","Parse error","Unterminated","Unexpected","Invalid","Missing","mismatched"];
            if any(contains(m,pats)), sev = "syntax_error"; end
            col = info(j).column; if numel(col)>1, col = col(1); end
            rows(end+1) = struct('file',string(files(k).name),'line',info(j).line, ...
                'column_start',col,'fixable',logical(info(j).fix),'severity',sev,'message',m); %#ok<AGROW>
        end
    catch ME
        rows(end+1) = struct('file',string(files(k).name),'line',NaN,'column_start',NaN, ...
            'fixable',false,'severity',"checkcode_failed",'message',string(ME.message)); %#ok<AGROW>
    end
end
T = struct2table(rows);
if isempty(T)
    T = table(strings(0,1),zeros(0,1),zeros(0,1),false(0,1),strings(0,1),strings(0,1), ...
        'VariableNames',{'file','line','column_start','fixable','severity','message'});
end
writetable(T,fullfile(outDir,'prod_checkcode.csv'),'Encoding','UTF-8');
syn = T(T.severity=="syntax_error",:);
fprintf('CHECKCODE files=%d messages=%d syntax_like=%d lint=%d files_with_messages=%d\n', ...
    n,height(T),height(syn),height(T)-height(syn),numel(unique(T.file)));
for k = 1:min(height(syn),30)
    fprintf('  [SYNTAX?] %s:%d %s\n',syn.file(k),syn.line(k),syn.message(k));
end
fprintf('CHECKCODE_DONE\n');
end
