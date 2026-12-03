function gui_tour(code_dir,outdir)
% 逐页截图并统计每页文字，用于界面整理前后对照。
% code_dir：要加载的界面代码目录；outdir：截图与 text_inventory.tsv 的输出目录。
addpath(code_dir,'-begin');
assert(strcmpi(fileparts(which('uwld_app')),code_dir));
if ~exist(outdir,'dir'), mkdir(outdir); end
fig = uwld_app('off');
closer = onCleanup(@() delete(fig));
quick = {'grid',96;'frames',4;'layers',20;'packets',2048;'directions',8};
for k = 1:size(quick,1)
    w = findall(fig,'Tag',['uwld_param_' quick{k,1}]);
    w.Value = quick{k,2};
    if ~isempty(w.ValueChangedFcn), feval(w.ValueChangedFcn,w,[]); end
end
press(findall(fig,'Tag','uwld_start'));
fid = fopen(fullfile(outdir,'text_inventory.tsv'),'w','n','UTF-8');
fprintf(fid,'shot\tkind\ttype\tchars\ttext\n');
n = 0;
for key = ["setup","results","analysis"]
    press(findall(fig,'Tag',"uwld_nav_"+key));
    if key=="analysis"
        % 让分析页有结果，便于看结果区的文字量
        for caption = ["▶ 运行多场景扫描","▶ 计算所有方案","▶ 计算湍流统计"]
            press(findall(fig,'Type','uibutton','Text',caption));
        end
        press(findall(fig,'Tag','uwld_fit_malaga'));
    end
    page = findall(fig,'Tag',"uwld_"+key+"_tab");
    tabs = findall(page,'Type','uitab');
    for t = 1:numel(tabs)
        if numel(findall(tabs(t),'Type','uitab'))>1, continue; end   % 只截叶子页
        select_path(tabs(t));
        drawnow; pause(0.2);
        n = n+1;
        name = sprintf('%02d_%s_%s',n,key,tab_path(tabs(t)));
        exportapp(fig,fullfile(outdir,[name '.png']));
        inventory(fid,name,tabs(t));
    end
end
inventory(fid,'00_chrome',findall(fig,'Type','uigridlayout','-depth',2));
fclose(fid);
fprintf('TOUR %d screenshots in %s\n',n,outdir);
end

function press(b)
if isempty(b), return; end
b = b(1);
try
    feval(b.ButtonPushedFcn,b,[]);
catch err
    fprintf('TOUR press "%s" failed: %s\n',b.Text,err.message);
end
end

function select_path(tab)
chain = {};
obj = tab;
while ~isempty(obj) && ~isa(obj,'matlab.ui.Figure')
    if isa(obj,'matlab.ui.container.Tab'), chain{end+1} = obj; end %#ok<AGROW>
    obj = obj.Parent;
end
for j = numel(chain):-1:1
    t = chain{j}; g = t.Parent; old = g.SelectedTab;
    g.SelectedTab = t;
    if ~isequal(old,t) && ~isempty(g.SelectionChangedFcn)
        try
            feval(g.SelectionChangedFcn,g,struct('NewValue',t,'OldValue',old,'Source',g, ...
                'EventName','SelectionChanged'));
        catch err
            fprintf('TOUR select "%s" failed: %s\n',t.Title,err.message);
        end
    end
end
end

function s = tab_path(tab)
parts = strings(0);
obj = tab;
while ~isempty(obj) && ~isa(obj,'matlab.ui.Figure')
    if isa(obj,'matlab.ui.container.Tab'), parts(end+1) = string(obj.Title); end %#ok<AGROW>
    obj = obj.Parent;
end
s = char(strjoin(flip(parts),'-'));
s = regexprep(s,'[\\/:*?"<>| ]','_');
end

function inventory(fid,shot,roots)
seen = [];
for root = roots(:).'
    objs = findall(root);
    for o = objs(:).'
        if any(seen==o), continue; end
        seen = [seen o]; %#ok<AGROW>
        [txt,kind] = visible_text(o);
        if strlength(txt)>0
            fprintf(fid,'%s\t%s\t%s\t%d\t%s\n',shot,kind,class(o),strlength(txt), ...
                regexprep(txt,'[\t\r\n]+',' / '));
        end
        if isprop(o,'Tooltip') && ~isempty(o.Tooltip)
            tip = strjoin(string(o.Tooltip),' / ');
            fprintf(fid,'%s\ttooltip\t%s\t%d\t%s\n',shot,class(o),strlength(tip), ...
                regexprep(tip,'[\t\r\n]+',' / '));
        end
    end
end
end

function [txt,kind] = visible_text(o)
txt = ""; kind = "visible";
switch class(o)
    case {'matlab.ui.control.Label','matlab.ui.control.Button','matlab.ui.control.CheckBox', ...
            'matlab.ui.control.StateButton'}
        txt = strjoin(string(o.Text),' / ');
    case 'matlab.ui.control.TextArea'
        txt = strjoin(string(o.Value),' / ');
    case 'matlab.ui.control.DropDown'
        if ~isempty(o.Items)
            if isempty(o.ItemsData), txt = string(o.Value);
            else
                data = o.ItemsData; if ~iscell(data), data = num2cell(data); end
                k = find(cellfun(@(v) isequal(v,o.Value),data),1);
                if ~isempty(k), txt = string(o.Items{k}); end
            end
        end
    case 'matlab.ui.container.Panel'
        txt = string(o.Title);
    case 'matlab.ui.container.Tab'
        txt = string(o.Title); kind = "tab";
    case 'matlab.ui.control.Table'
        if ~isempty(o.ColumnName), txt = strjoin(string(o.ColumnName),' | '); end
    case 'matlab.ui.control.UIAxes'
        txt = strjoin([string(o.Title.String) string(o.XLabel.String) string(o.YLabel.String)],' | ');
        if strlength(strrep(txt,' | ',''))==0, txt = ""; end
end
if ismissing(txt), txt = ""; end
end
