function frame_gui(root,outdir)
% 「接收波形回放 → 调制与编码」页签的界面核对。
% G1 直接内嵌页面（同一案例）：初始状态、计算后表格与直接调用 uwld_replay_modem 的结果逐格相同、
%    换孔径与改噪声后清空、块数超限的提示、原有未编码与 LDPC 页签照常、页签尺寸与截图；
% G2 主界面：快速仿真后打开接收波形回放，调制与编码页签可计算。
if nargin<1, root = 'E:/UWLD'; end
if nargin<2, outdir = fileparts(mfilename('fullpath')); end
addpath(root,'-begin');
assert(strcmpi(strrep(fileparts(which('uwld_receiver_replay')),'\','/'),strrep(root,'\','/')));
ok = true;
p = uwld_defaults();
p.grid = 96; p.frames = 8; p.layers = 20; p.packets = 2048; p.directions = 8;
r = uwld_run(p);
if iscell(r), r = r{1}; end
runs = {r};

%% G1 内嵌页面
fig = uifigure('Visible','off','Position',[60 60 1456 880]);
closer = onCleanup(@() delete(fig));
host = uigridlayout(fig,[1 1],'Padding',[0 0 0 0]);
groups = uitabgroup(host);
tab = uitab(groups,'Title','接收波形回放');
uwld_receiver_replay(tab,struct('runs',{runs},'folder',"",'run_index',1,'seed_index',1, ...
    'dose','medium','frame',3));
drawnow;
t = @(name) findall(fig,'Tag',['uwld_replay_' name]);
modemTab = t('modem_tab');
groupsIn = modemTab.Parent;
groupsIn.SelectedTab = modemTab;
drawnow;
rate = t('modem_rate'); blocks = t('modem_blocks'); mode = t('modem_modulation');
fec = t('modem_fec'); run = t('modem_run'); table = t('modem_stats'); status = t('modem_status');
radius = t('radius'); noise = t('noise');
fprintf('G1 tabs: %s\n',strjoin(string({groupsIn.Children.Title}),' | '));
fprintf('G1 initial: rate %.4g Mb/s, blocks %d, mode %s, fec %s, button %s, status "%s", rows %d\n', ...
    rate.Value,blocks.Value,mode.Value,fec.Value,run.Enable,status.Text,size(table.Data,1));
ok = ok && rate.Value==1 && blocks.Value==1 && strcmp(run.Enable,'on') && isempty(table.Data) && ...
    startsWith(status.Text,'半径 3 mm');
pos = getpixelposition(table,true);
fprintf('G1 table pixel size %.0f x %.0f; tab group %.0f x %.0f\n',pos(3),pos(4), ...
    groupsIn.Position(3),groupsIn.Position(4));
uncodedBefore = t('stats').Data;

% 4-PPM + RS，每帧 4 块
set_value(mode,'4-PPM'); set_value(fec,'RS'); set_value(blocks,4);
tic; press(run); el = toc;
session = uwld_receiver_session(r,1,"medium",IncludeProtected=true);
ch = uwld_replay_channel(r,1,session);
rec = session.ook.config;
seed = mod(671281+session.seed,2^32);
o1 = uwld_replay_modem(ch.ballistic_w(:,:,1),ch.scatter_w(:,:,1),session.frame0,seed,session.included, ...
    session.fps,session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
o2 = uwld_replay_modem(ch.protected_ballistic_w(:,:,1),ch.protected_scatter_w(:,:,1),session.frame0,seed, ...
    session.protected.included,session.fps,session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
expected = expected_table(o1,o2);
fprintf('G1 4-PPM/RS %.1f s; status "%s"\n',el,status.Text);
disp(table.Data);
same = isequal(table.Data,expected);
fprintf('G1 table equals direct uwld_replay_modem: %d; tooltip lines %d\n',same, ...
    numel(splitlines(string(status.Tooltip))));
ok = ok && same && contains(status.Text,'4-PPM') && contains(status.Text,'RS(255,223)');
exportapp(fig,fullfile(outdir,'调制与编码页签.png'));

% 换孔径：清空并可重新计算
set_value(radius,2);
fprintf('G1 after radius switch: rows %d, button %s, status "%s"\n',size(table.Data,1),run.Enable,status.Text);
ok = ok && isempty(table.Data) && strcmp(run.Enable,'on') && startsWith(status.Text,'半径 0.55 mm');
set_value(radius,1);
fprintf('G1 back to 3 mm: rows %d, equal to the stored result %d\n',size(table.Data,1), ...
    isequal(table.Data,expected));
ok = ok && isequal(table.Data,expected);
press(run);
ok = ok && isequal(table.Data,expected);
% 改判决噪声：清空
set_value(noise,noise.Value*1.5);
fprintf('G1 after noise edit: rows %d, button %s\n',size(table.Data,1),run.Enable);
ok = ok && isempty(table.Data) && strcmp(run.Enable,'on');
% 块数超限
set_value(fec,'LDPC'); set_value(blocks,2);
press(run);
fprintf('G1 LDPC with 2 blocks per frame: "%s"\n',status.Text);
ok = ok && contains(status.Text,'最多传 1 个码块') && isempty(table.Data);
% 默认：OOK 未编码，每帧 1 块，0.55 mm
set_value(mode,'OOK'); set_value(fec,'None'); set_value(blocks,1); set_value(radius,2);
press(run);
fprintf('G1 OOK/None 0.55 mm: status "%s"\n',status.Text);
disp(table.Data);
ok = ok && size(table.Data,1)==4 && all(cellfun(@ischar,table.Data(:)));
% 原有页签：未编码表与改噪声前相同口径；LDPC 页签可算
set_value(noise,noise.Value/1.5);
set_value(radius,1);
fprintf('G1 uncoded table unchanged after round trip: %d\n',isequal(t('stats').Data,uncodedBefore));
ok = ok && isequal(t('stats').Data,uncodedBefore);
ldpc = t('ldpc_run');
fprintf('G1 LDPC tab button %s, status "%s"\n',ldpc.Enable,t('ldpc_status').Text);
delete(fig); clear closer

%% G2 主界面
app = uwld_app('off');
appCloser = onCleanup(@() delete(app));
w = @(k) findall(app,'Tag',['uwld_param_' k]);
quick = {'grid',96;'frames',8;'layers',20;'packets',2048;'directions',8};
for k = 1:size(quick,1), set_value(w(quick{k,1}),quick{k,2}); end
press(findall(app,'Tag','uwld_start'));
summary = findall(app,'Tag','uwld_result_views');
receiver = findall(app,'Tag','uwld_result_receiver');
old = summary.SelectedTab;
summary.SelectedTab = receiver;
feval(summary.SelectionChangedFcn,summary,struct('NewValue',receiver,'OldValue',old));
a = @(name) findall(app,'Tag',['uwld_replay_' name]);
tabIn = a('modem_tab'); tabIn.Parent.SelectedTab = tabIn;
set_value(a('modem_modulation'),'DCO-OFDM-16QAM'); set_value(a('modem_fec'),'Turbo');
press(a('modem_run'));
data = a('modem_stats').Data;
fprintf('G2 app: DCO-OFDM 16-QAM/Turbo status "%s", rows %d\n',a('modem_status').Text,size(data,1));
disp(data);
ok = ok && size(data,1)==4 && contains(a('modem_status').Text,'DCO-OFDM');
drawnow;
exportapp(app,fullfile(outdir,'主界面_调制与编码页签.png'));
fprintf('FRAME_GUI %s\n',pass(ok));
end

function data = expected_table(o1,o2)
names = {'固定在光轴','沿用上一帧','匀速预测','滤波保护'};
data = cell(4,5);
for j = 1:4
    data(j,:) = {names{j},'0','—','—','—'};
    o = o1; idx = j;
    if j==4, o = o2; idx = 1; end
    if isempty(o) || o.frame_count(idx)==0, continue; end
    data(j,2:5) = {sprintf('%d',o.frame_count(idx)),sprintf('%.3g',o.coded_ber(idx)), ...
        sprintf('%.3g',o.ber(idx)),sprintf('%d / %d',o.total_block_errors(idx),o.block_count(idx))};
end
end

function set_value(widget,value)
widget.Value = value;
if ~isempty(widget.ValueChangedFcn)
    feval(widget.ValueChangedFcn,widget,struct('Value',value,'PreviousValue',[]));
end
end

function press(b)
feval(b.ButtonPushedFcn,b,[]);
end

function s = pass(ok)
s = 'FAIL';
if ok, s = 'PASS'; end
end
