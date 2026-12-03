function gui_check()
% 界面整理核对：
% A 参数控件与说明：每个说明键有唯一控件且悬停提示含说明正文；控件数与改前相同。
% B 收集的参数：默认值、改动若干值后，改后界面 collect 得到的结构与改前界面逐项相同，
%   即送入 uwld_run 的仿真输入不变。
% C 依赖变灰：均匀速度、对照孔径、NEE 方向数随开关变灰；物理噪声项随噪声模型变灰（原有）。
% D 改名后的按钮与读数：载入 CSV 按钮、强制重算、格距读数、对照与保存按钮可用。
% E 结果页与分析页：光斑与功率统计表、跟踪与误码、接收回放、BER 方案、湍流统计、Málaga、研究工具各项可运行。
root = 'C:\Users\qq226\AppData\Local\Temp\aud\gui';
old = fullfile(root,'src_before');
prod = 'E:\UWLD';
addpath(prod);
ok = true;
h = uwld_parameter_help();
% ---- A
fig = make_app(prod);
closer = onCleanup(@() delete(fig));
n = 0;
for i = 1:height(h)
    key = char(h.key(i));
    pick = [];
    for tag = ["uwld_param_","uwld_profile_","uwld_"]+string(key)
        hit = findall(fig,'Tag',tag);
        if ~isempty(hit), pick = hit; break; end
    end
    good = isscalar(pick) && contains(string(pick.Tooltip),h.detail(i));
    n = n + good;
    if ~good, fprintf('A missing control or tooltip: %s\n',key); end
end
fprintf('A parameter controls with help tooltip: %d/%d\n',n,height(h));
ok = ok && n==height(h);
% ---- B collect() identical between old and new GUI for defaults and for edited values
edits = {'distance_m',7; 'wavelength_m',450; 'window_m',30; 'grid',144; 'frames',6; 'fps',30; ...
    'velocity_mode','uniform'; 'vx_m_s',12; 'dual',false; 'nee',false; 'mode','preview'; ...
    'noise_model','physical'; 'apd_gain',10; 'display','native'; 'layers',40};
new_cfg = collect_with(prod,edits);
old_cfg = collect_with(old,edits);
use(prod);                                   % 之后的回调按名称调用的都是改后文件
assert(strcmpi(fileparts(which('uwld_receiver_replay')),prod));
same_cfg = isequaln(new_cfg.default,old_cfg.default) && isequaln(new_cfg.edited,old_cfg.edited);
fprintf('B collect(): defaults identical %d, after %d edits identical %d\n', ...
    isequaln(new_cfg.default,old_cfg.default),size(edits,1),isequaln(new_cfg.edited,old_cfg.edited));
ok = ok && same_cfg;
% ---- C dependent greying in the new GUI
w = @(k) findall(fig,'Tag',['uwld_param_' k]);
states = @() [string(w('vx_m_s').Enable) string(w('comparison_radius_m').Enable) string(w('directions').Enable)];
s0 = states();
set_value(w('velocity_mode'),'uniform'); set_value(w('dual'),false); set_value(w('nee'),false);
s1 = states();
set_value(w('velocity_mode'),'profile'); set_value(w('dual'),true); set_value(w('nee'),true);
s2 = states();
fprintf('C greying (vx, comparison radius, directions): default %s | toggled %s | back %s\n', ...
    strjoin(s0,'/'),strjoin(s1,'/'),strjoin(s2,'/'));
ok = ok && isequal(s0,["off" "on" "on"]) && isequal(s1,["on" "off" "off"]) && isequal(s2,s0);
% ---- D renamed buttons and readouts
readout = findall(fig,'Tag','uwld_sampling_readout');
set_value(w('window_m'),48); set_value(w('grid'),192);
fprintf('D sampling readout after window 48 mm, grid 192: "%s"\n',readout.Text);
ok = ok && contains(readout.Text,'0.25 mm');
set_value(w('window_m'),24); set_value(w('grid'),96);
profiles = findall(fig,'-regexp','Tag','^uwld_profile_');
fprintf('D CSV buttons: %d (%s)\n',numel(profiles),strjoin(unique(string({profiles.Text})),', '));
ok = ok && numel(profiles)==4 && all(string({profiles.Text})=="载入 CSV…");
force = findall(fig,'Tag','uwld_force');
fprintf('D force checkbox text "%s", tooltip has detail %d\n',force.Text, ...
    contains(string(force.Tooltip),h.detail(h.key=="force")));
% ---- E run and exercise every page with quick settings
quick = {'grid',96;'frames',24;'layers',20;'packets',2048;'directions',8};
for k = 1:size(quick,1), set_value(w(quick{k,1}),quick{k,2}); end
press(findall(fig,'Tag','uwld_start'));
status = findall(fig,'Tag','uwld_status');
stats = findall(fig,'Tag','uwld_power_stats');
summary = findall(fig,'Tag','uwld_result_views');
fprintf('E run: status "%s"; power table %dx%d first row %s\n',status.Text,size(stats.Data), ...
    strjoin(string(stats.Data(1,:)),' | '));
ok = ok && strcmp(status.Text,'仿真已完成') && isequal(size(stats.Data),[2 4]);
link = findall(fig,'Tag','uwld_link_tab');
summary.SelectedTab = link;
press(findall(fig,'Tag','uwld_link_run'));
table = findall(fig,'Tag','uwld_link_table');
fprintf('E tracking and BER table rows %d\n',size(table.Data,1));
ok = ok && size(table.Data,1)==6;
receiver = findall(fig,'Tag','uwld_result_receiver');
summary.SelectedTab = receiver;
feval(summary.SelectionChangedFcn,summary,struct('NewValue',receiver,'OldValue',link));
replay = findall(fig,'Tag','uwld_replay_stats');
fprintf('E receiver replay table %dx%d, all cells text %d\n',size(replay.Data), ...
    all(cellfun(@ischar,replay.Data(:))));
ok = ok && size(replay.Data,1)==4 && all(cellfun(@ischar,replay.Data(:)));
press(findall(fig,'Tag','uwld_nav_analysis'));
for caption = ["▶ 运行多场景扫描","▶ 计算所有方案","▶ 计算湍流统计"]
    press(findall(fig,'Type','uibutton','Text',caption));
end
ber = findall(fig,'Tag','uwld_ber_results');
areas = findall(fig,'Type','uitextarea');
turb = areas(arrayfun(@(a) ~isempty(a.Value) && startsWith(string(a.Value{1}),'湍流强度'),areas));
fprintf('E BER table rows %d; turbulence summary found %d, first line "%s"\n',size(ber.Data,1), ...
    numel(turb),string(turb(1).Value{1}));
ok = ok && size(ber.Data,1)==5 && isscalar(turb);
press(findall(fig,'Tag','uwld_fit_malaga'));
malaga = findall(fig,'Tag','uwld_malaga_summary');
fprintf('E Málaga summary: %s\n',strjoin(string(malaga.Value),' / '));
ok = ok && (startsWith(malaga.Value{1},'拟合参数') || contains(malaga.Value{1},'不适用'));
tab = findall(fig,'Tag','uwld_modem_tab');
research = tab.Parent;
analysis = research.Parent;
while ~isa(analysis,'matlab.ui.container.Tab'), analysis = analysis.Parent; end
analysis.Parent.SelectedTab = analysis;
existing = findobj(research.Children,'flat','Title','案例研究');
research.SelectedTab = existing;
press(findall(fig,'Tag','uwld_cir_run'));
view = findall(fig,'Tag','uwld_research_table');
cir_rows = size(view.Data,1);
press(findall(fig,'Tag','uwld_guarded_compare'));
fprintf('E research: CIR rows %d, tracking comparison rows %d\n',cir_rows,height(view.Data));
ok = ok && cir_rows>0 && height(view.Data)==8;
research.SelectedTab = tab;
feval(research.SelectionChangedFcn,research,struct('NewValue',tab,'OldValue',existing));
press(findall(fig,'Tag','uwld_modem_run'));
modem = findall(fig,'Tag','uwld_modem_errors');
mstatus = findall(fig,'Tag','uwld_modem_status');
fprintf('E modem rows %d, status lines %d: %s\n',size(modem.Data,1),numel(mstatus.Value), ...
    strjoin(string(mstatus.Value),' / '));
ok = ok && size(modem.Data,1)==3;
fprintf('GUI CHECK all pass %d\n',ok);
end

function fig = make_app(folder)
use(folder);
fig = uwld_app('off');
end

function out = collect_with(folder,edits)
fig = make_app(folder);
closer = onCleanup(@() delete(fig));
out.default = probe(fig);
for k = 1:size(edits,1)
    set_value(findall(fig,'Tag',['uwld_param_' edits{k,1}]),edits{k,2});
end
out.edited = probe(fig);
end

function p = probe(fig)
% 界面的 collect() 是 uwld_app 的嵌套函数，作为 get_config 传给研究工具面板。
% 从面板批次按钮回调的工作区取出这个句柄并调用，得到运行仿真时实际使用的参数结构。
button = findall(fig,'Tag','uwld_batch_cases');
info = functions(button.ButtonPushedFcn);
workspace = info.workspace{1};
assert(isfield(workspace,'get_config'),'无法取得界面的 collect 句柄。');
p = workspace.get_config();
end

function use(folder)
others = {'E:\UWLD','C:\Users\qq226\AppData\Local\Temp\aud\gui\src_before'};
for k = 1:numel(others)
    if contains(path,others{k}) && ~strcmpi(others{k},'E:\UWLD'), rmpath(others{k}); end
end
addpath('E:\UWLD');
if ~strcmpi(folder,'E:\UWLD'), addpath(folder,'-begin'); end
clear functions %#ok<CLFUNC>
assert(strcmpi(fileparts(which('uwld_app')),folder),'uwld_app not taken from %s',folder);
end

function set_value(widget,value)
widget.Value = value;
if ~isempty(widget.ValueChangedFcn), feval(widget.ValueChangedFcn,widget,[]); end
end

function press(b)
b = b(1);
feval(b.ButtonPushedFcn,b,[]);
end
