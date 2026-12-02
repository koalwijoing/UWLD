function modem_gui()
% 界面核对：快速运行一次仿真，进入「分析工具 → 研究工具 → 调制与编码」，逐项运行并截图。
addpath('E:\UWLD');
here = fileparts(mfilename('fullpath'));
fig = uwld_app('off');
cleanup = onCleanup(@() delete(fig)); %#ok<NASGU>
quick = {'grid',96;'frames',2;'layers',20;'packets',2048;'directions',8};
for k = 1:size(quick,1)
    widget = findall(fig,'Tag',['uwld_param_' quick{k,1}]);
    widget.Value = quick{k,2};
    if ~isempty(widget.ValueChangedFcn), feval(widget.ValueChangedFcn,widget,[]); end
end
start = findall(fig,'Tag','uwld_start');
feval(start.ButtonPushedFcn,start,[]);
nav = findall(fig,'Tag','uwld_nav_analysis');
feval(nav.ButtonPushedFcn,nav,[]);
tab = findall(fig,'Tag','uwld_modem_tab');
assert(isscalar(tab),'没有找到调制与编码页。');
research = tab.Parent;                               % 研究工具内的子页组
experiments = research.Parent;
while ~isa(experiments,'matlab.ui.container.Tab'), experiments = experiments.Parent; end
experiments.Parent.SelectedTab = experiments;
research.SelectedTab = tab;
feval(research.SelectionChangedFcn,research,struct('NewValue',tab,'OldValue',[]));
mode = findall(fig,'Tag','uwld_modem_modulation');
fec = findall(fig,'Tag','uwld_modem_fec');
blocks = findall(fig,'Tag','uwld_modem_blocks');
radius = findall(fig,'Tag','uwld_modem_aperture');
rate = findall(fig,'Tag','uwld_modem_rate');
run = findall(fig,'Tag','uwld_modem_run');
table = findall(fig,'Tag','uwld_modem_errors');
status = findall(fig,'Tag','uwld_modem_status');
fprintf('GUI modem tab: %d modulations %s; %d codes %s; apertures %s; default net rate %g Mb/s; blocks limit [%g %g]\n', ...
    numel(mode.ItemsData),strjoin(string(mode.ItemsData),'/'),numel(fec.ItemsData), ...
    strjoin(string(fec.ItemsData),'/'),strjoin(string(radius.Items),'/'),rate.Value,blocks.Limits);
combos = {'OOK','None';'8-PAM','RS';'16-PPM','Turbo';'DCO-OFDM-16QAM','LDPC'};
ok = true;
for q = 1:size(combos,1)
    mode.Value = combos{q,1}; fec.Value = combos{q,2}; blocks.Value = 2;
    tic; feval(run.ButtonPushedFcn,run,[]); t = toc;
    rows = size(table.Data,1);
    first = string(status.Value{1});
    pass = rows==3 && contains(first,string(mode.Items{strcmp(mode.ItemsData,combos{q,1})})) && ...
        contains(first,string(fec.Items{strcmp(fec.ItemsData,combos{q,2})}));
    ok = ok && pass;
    fprintf('GUI %-15s %-5s: table rows %d, info BER %s, %.1f s, status "%s", pass %d\n',combos{q,1},combos{q,2}, ...
        rows,string(table.Data{2,4}),t,first,pass);
end
drawnow;
exportapp(fig,fullfile(here,'调制与编码界面.png'));
% 原「案例研究」子页仍可用：静态时延与链路误码
existing = findobj(research.Children,'flat','Title','案例研究');
research.SelectedTab = existing;
cir = findall(fig,'Tag','uwld_cir_run');
feval(cir.ButtonPushedFcn,cir,[]);
view = findall(fig,'Tag','uwld_research_table');
fprintf('GUI case-study page: CIR table rows %d, tab group fills page %d (size %s px)\n', ...
    size(view.Data,1),research.Position(3)>800,mat2str(round(research.Position(3:4))));
ok = ok && size(view.Data,1)>0 && research.Position(3)>800;
drawnow;
exportapp(fig,fullfile(here,'案例研究界面.png'));
fprintf('GUI all checks pass %d\n',ok);
end
