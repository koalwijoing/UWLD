function view = uwld_receiver_replay(parent,current_case)
% 将案例的相机光斑、孔径接收功率和 OOK 数据关联到同一时间。
% 「调制与编码」页签在同一逐帧信道上回放其他调制方式与纠错编码（uwld_replay_modem）。
% 传入结果子页时内嵌。current_case 可提供主窗口已经载入的结果。
% 传入 on/off 时返回独立窗口。
if nargin == 0, parent = 'on'; end
if nargin < 2, current_case = []; end
C = uwld_ui_theme();
ink = C.text;
accent = C.accent;
colors = [.23 .35 .58; .74 .33 .09; .52 .39 .56; .02 .46 .40];
styles = {'-','--',':','-'};
methodNames = {'固定在光轴','沿用上一帧','匀速预测','滤波保护'};
protectedIndex = numel(methodNames);
session = [];
receiver = [];
caseRuns = {};
caseFolder = "";
exampleLevels = [0 3 6];
exampleSeeds = 638000:638004;
busy = false;
stopRequested = false;
progressTick = [];
ldpcKey = [];
ldpcResult = [];
modemKey = [];
modemResult = [];
modemChannel = [];
modemCaseRate = NaN;
modemCaseLink = "";
caseLink = uwld_link_settings();
sessionRun = [];
sessionSeedIndex = [];

embedded = isa(parent,'matlab.ui.container.Tab');
if embedded
    window = ancestor(parent,'figure');
else
    screen = get(groot,'ScreenSize');
    w = min(1320,screen(3)-36);
    h = min(835,screen(4)-94);
    window = uifigure('Name','UWLD · 接收端联合回放','Visible',parent, ...
        'Tag','uwld_receiver_replay','Color',C.panel, ...
        'Position',[max(1,round((screen(3)-w)/2)),max(30,round((screen(4)-h)/2)),w,h]);
    parent = window;
end
layout = uigridlayout(parent,[5 1],'RowHeight',{28,51,'1.1x','1x',22}, ...
    'RowSpacing',9,'Padding',[12 9 12 8],'BackgroundColor',C.panel);
view = window;
if embedded, view = layout; end
sourceColumns = {'1x',121,80};
if isempty(current_case), sourceColumns{2} = 96; end
sourceBar = uigridlayout(layout,[1 numel(sourceColumns)],'ColumnWidth',sourceColumns, ...
    'Padding',[9 0 8 0],'BackgroundColor',C.white);
sourceLabel = uilabel(sourceBar,'Text','6F 仿真归档 · 5 m · 532 nm', ...
    'Tag','uwld_replay_source','FontColor',ink,'FontWeight','bold');
uilabel(sourceBar,'Text','判决噪声 (µA)','HorizontalAlignment','right','FontColor',ink);
receiverNoise = uieditfield(sourceBar,'numeric','Limits',[realmin Inf], ...
    'Tag','uwld_replay_noise','ValueChangedFcn',@change_noise, ...
    'Tooltip','初值随案例载入。在此修改可用同一光场重新判决。');
importButton = [];
if isempty(current_case)
    importButton = uibutton(sourceBar,'Text','载入案例','Tag','uwld_replay_import', ...
        'Tooltip','选择包含 MATLAB 或兼容 Python 仿真结果的目录。', ...
        'ButtonPushedFcn',@import_case);
else
    sourceLabel.Text = '正在准备当前结果';
end
controls = uigridlayout(layout,[2 8],'RowHeight',{18,27}, ...
    'ColumnWidth',{86,106,78,120,93,82,'1x',82}, ...
    'RowSpacing',2,'Padding',[9 0 9 0],'BackgroundColor',C.panel);
level = choice(1,'子谐波',{'0 级','3 级','6 级'},exampleLevels,6, ...
    'level',@(~,~)load_sequence());
seed = choice(2,'波动种子',cellstr(string(exampleSeeds)),exampleSeeds,638004, ...
    'seed',@(~,~)load_sequence());
dose = choice(3,'相机信号',{'高','中','低'},{'high','medium','low'},'medium', ...
    'dose',@(~,~)load_sequence());
method = choice(4,'对准方法',methodNames,1:protectedIndex,protectedIndex,'method',@select_view);
radius = choice(5,'接收半径',{'0.55 mm','3 mm'},1:2,1,'radius',@select_view);
position(uilabel(controls,'Text','帧','FontColor',ink),1,6);
frame = uispinner(controls,'Tag','uwld_replay_frame','Limits',[3 100], ...
    'Value',50,'RoundFractionalValues','on','Step',1,'ValueChangedFcn',@set_frame, ...
    'Tooltip','从 1 开始计帧。原三种方法用共同有效帧，滤波保护用自身有效帧。');
position(frame,2,6);
position(uilabel(controls,'Text','时间轴','FontColor',ink),1,7);
slider = uislider(controls,'Tag','uwld_replay_slider','Limits',[3 100], ...
    'MajorTicks',[],'MinorTicks',[],'Value',50,'ValueChangedFcn',@set_frame);
position(slider,2,7);
frameButtons = uigridlayout(controls,[1 2],'ColumnWidth',{'1x','1x'}, ...
    'ColumnSpacing',4,'Padding',[0 0 0 0]);
position(frameButtons,2,8);
back = uibutton(frameButtons,'Text','◀','Tooltip','上一帧','ButtonPushedFcn',@(~,~) step(-1));
next = uibutton(frameButtons,'Text','▶','Tooltip','下一帧','ButtonPushedFcn',@(~,~) step(1));
top = uigridlayout(layout,[1 2],'ColumnWidth',{'0.9x','1.55x'}, ...
    'ColumnSpacing',10,'Padding',[0 0 0 0]);
scenePanel = uipanel(top,'Title','相机观测', ...
    'FontWeight','bold','FontSize',13,'ForegroundColor',ink,'BackgroundColor',C.white,'BorderType','none');
sceneGrid = uigridlayout(scenePanel,[2 1],'RowHeight',{'1x',21}, ...
    'RowSpacing',1,'Padding',[4 2 4 1],'BackgroundColor',C.white);
sceneAx = uiaxes(sceneGrid,'Tag','uwld_replay_spot');
spot = imagesc(sceneAx,[0 1],[0 1],zeros(2));
axis(sceneAx,'xy'); axis(sceneAx,'image');
hold(sceneAx,'on');
colormap(sceneAx,parula);
circle = plot(sceneAx,NaN,NaN,'w-','LineWidth',1.4);
target = plot(sceneAx,NaN,NaN,'+','Color',[1 .46 .61],'LineWidth',1.9,'MarkerSize',12);
command = plot(sceneAx,NaN,NaN,'wx','LineWidth',1.7,'MarkerSize',8);
xlabel(sceneAx,'x (mm)'); ylabel(sceneAx,'y (mm)');
cbar = colorbar(sceneAx);
cbar.Label.String = '相机读数 (e⁻)';
sceneFooter = uigridlayout(sceneGrid,[1 2],'ColumnWidth',{'1x',77}, ...
    'Padding',[3 0 3 0],'ColumnSpacing',3,'BackgroundColor',C.white);
sceneNote = uilabel(sceneFooter,'Text','+ 光斑中心　 × 指令位置　 ○ 孔径', ...
    'HorizontalAlignment','center','FontColor',ink);
fullView = uicheckbox(sceneFooter,'Text','显示全窗','Tag','uwld_replay_fullview', ...
    'Tooltip','局部视图围绕光轴和指令孔径。', ...
    'ValueChangedFcn',@select_view);

powerPanel = uipanel(top,'Title','孔径接收功率','Tooltip','单击曲线区域可跳到该时刻。', ...
    'FontWeight','bold','FontSize',13,'ForegroundColor',ink,'BackgroundColor',C.white,'BorderType','none');
powerGrid = uigridlayout(powerPanel,[2 1],'RowHeight',{'1x','1x'}, ...
    'RowSpacing',1,'Padding',[4 3 6 1],'BackgroundColor',C.white);
powerAxes = gobjects(2,1);
powerLines = gobjects(numel(methodNames),2);
markers = gobjects(2,1);
for axisIndex = 1:2
    ax = uiaxes(powerGrid,'Tag',sprintf('uwld_replay_power%d',axisIndex));
    powerAxes(axisIndex) = ax;
    hold(ax,'on'); grid(ax,'on');
    for traceIndex = 1:numel(methodNames)
        powerLines(traceIndex,axisIndex) = plot(ax,NaN,NaN,styles{traceIndex},'Color',colors(traceIndex,:), ...
            'LineWidth',1.3,'HitTest','off');
    end
    markers(axisIndex) = xline(ax,0,'-','Color',[.32 .32 .32],'HandleVisibility','off', ...
        'HitTest','off');
    ax.ButtonDownFcn = @pick_time;
    disableDefaultInteractivity(ax);
    ylabel(ax,'功率 (µW)');
end
title(powerAxes(1),'半径 0.55 mm'); title(powerAxes(2),'半径 3 mm');
legend(powerAxes(1),powerLines(:,1),methodNames,'Location','northeast', ...
    'Orientation','horizontal','FontSize',9,'AutoUpdate','off');
xlabel(powerAxes(2),'信道时间 (s)');

bottom = uigridlayout(layout,[1 2],'ColumnWidth',{'1.55x','1x'}, ...
    'ColumnSpacing',10,'Padding',[0 0 0 0]);
wavePanel = uipanel(bottom,'Title','OOK 接收波形 · 导频后的前 24 个数据比特', ...
    'FontWeight','bold','FontSize',13,'ForegroundColor',ink,'BackgroundColor',C.white,'BorderType','none');
waveGrid = uigridlayout(wavePanel,[2 1],'RowHeight',{45,'1x'}, ...
    'RowSpacing',0,'Padding',[3 0 6 1],'BackgroundColor',C.white);
bitAx = uiaxes(waveGrid,'Tag','uwld_replay_bits');
bitLine = stairs(bitAx,NaN,NaN,'Color',ink,'LineWidth',1.5);
ylim(bitAx,[-.22 1.22]); bitAx.YTick = [0 1]; bitAx.XTick = [];
ylabel(bitAx,'发送');
waveAx = uiaxes(waveGrid,'Tag','uwld_replay_wave');
hold(waveAx,'on'); grid(waveAx,'on');
rxLine = plot(waveAx,NaN,NaN,'Color',[.21 .42 .61],'LineWidth',1);
decision = plot(waveAx,NaN,NaN,'o','Color',accent,'MarkerFaceColor',accent,'MarkerSize',3.5);
threshold = yline(waveAx,0,'--','Color',[.61 .32 .11],'LineWidth',1.3);
bad = plot(waveAx,NaN,NaN,'x','Color',[.8 .12 .18],'LineWidth',1.9,'MarkerSize',9);
legend(waveAx,[rxLine,decision,threshold,bad],{'接收电流','积分判决点','导频门限','判错'}, ...
    'Location','northoutside','Orientation','horizontal','FontSize',9,'AutoUpdate','off');
xlabel(waveAx,'所选帧内的时间 (µs)'); ylabel(waveAx,'电流 (µA)');

statsTabs = uitabgroup(bottom);
uncodedTab = uitab(statsTabs,'Title','未编码 OOK');
ldpcTab = uitab(statsTabs,'Title','LDPC 1/2','Tag','uwld_replay_ldpc_tab');
statsGrid = uigridlayout(uncodedTab,[3 1],'RowHeight',{25,'1x',42}, ...
    'Padding',[8 4 8 4],'RowSpacing',4,'BackgroundColor',C.white);
frameStats = uilabel(statsGrid,'Text','','Tag','uwld_replay_selected','FontColor',ink, ...
    'FontWeight','bold','WordWrap','on');
stats = uitable(statsGrid,'Tag','uwld_replay_stats','RowName',{}, ...
    'ColumnName',{'方法','本帧 µW','本帧错数','本帧 BER','全段 BER'}, ...
    'ColumnWidth',{'5x','4x','3x','4x','4x'},'Data',cell(0,5), ...
    'BackgroundColor',[C.white; C.panel]);
ookFooter = uigridlayout(statsGrid,[1 2],'ColumnWidth',{'1x',0}, ...
    'ColumnSpacing',4,'Padding',[0 0 0 0],'BackgroundColor',C.white);
counts = uilabel(ookFooter,'Text','','WordWrap','on','FontColor',ink);
ookButton = uibutton(ookFooter,'Text','计算 OOK','Tag','uwld_replay_ook_run', ...
    'Visible','off','Enable','off','ButtonPushedFcn',@run_ook, ...
    'Tooltip','按案例速率逐比特回放全段有效帧，生成波形和精确误码计数。', ...
    'BackgroundColor',accent,'FontColor',C.white);
ldpcGrid = uigridlayout(ldpcTab,[4 1],'RowHeight',{25,26,'1x',26}, ...
    'Padding',[8 4 8 4],'RowSpacing',4,'BackgroundColor',C.white);
ldpcSelection = uilabel(ldpcGrid,'Text','','FontColor',ink,'FontWeight','bold');
ldpcButton = uibutton(ldpcGrid,'Text','用当前孔径与对准方法计算', ...
    'Tag','uwld_replay_ldpc_run','ButtonPushedFcn',@calculate_ldpc, ...
    'BackgroundColor',accent,'FontColor',C.white);
ldpcTable = uitable(ldpcGrid,'Tag','uwld_replay_ldpc_stats','RowName',{}, ...
    'ColumnName',{'统计项目','误码率','错误 / 总数'},'ColumnWidth',{'1x',76,119}, ...
    'Data',cell(0,3),'BackgroundColor',[C.white; C.panel]);
ldpcStatus = uilabel(ldpcGrid,'Text','','Tag','uwld_replay_ldpc_status','FontColor',ink);
modemTab = uitab(statsTabs,'Title','调制与编码','Tag','uwld_replay_modem_tab');
modemGrid = uigridlayout(modemTab,[4 1],'RowHeight',{24,24,'1x',22}, ...
    'Padding',[8 4 8 4],'RowSpacing',4,'BackgroundColor',C.white);
modemChoice = uigridlayout(modemGrid,[1 4],'ColumnWidth',{30,'1x',30,'1x'}, ...
    'ColumnSpacing',4,'Padding',[0 0 0 0],'BackgroundColor',C.white);
uilabel(modemChoice,'Text','调制','FontColor',ink);
modemMode = uidropdown(modemChoice,'Items',{'OOK','4-PAM','8-PAM','2-PPM','4-PPM','8-PPM', ...
    '16-PPM','DCO-OFDM（4-QAM）','DCO-OFDM（16-QAM）'},'ItemsData',{'OOK','4-PAM','8-PAM', ...
    '2-PPM','4-PPM','8-PPM','16-PPM','DCO-OFDM','DCO-OFDM-16QAM'},'Value','OOK', ...
    'Tag','uwld_replay_modem_modulation','ValueChangedFcn',@(~,~) update_modem(), ...
    'Tooltip',['初值取自「仿真设置 → 通信与噪声」。各方式平均发射光功率相同，' ...
    '等于“1”电平功率的一半；DCO-OFDM 的点数、循环前缀和偏置取自案例。']);
uilabel(modemChoice,'Text','编码','FontColor',ink);
modemFec = uidropdown(modemChoice,'Items',{'未编码','RS(255,223)','Turbo 1/3','DVB-S2 LDPC 1/2'}, ...
    'ItemsData',{'None','RS','Turbo','LDPC'},'Value','None','Tag','uwld_replay_modem_fec', ...
    'ValueChangedFcn',@(~,~) update_modem(), ...
    'Tooltip','初值取自「仿真设置 → 通信与噪声」。RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');
modemInputs = uigridlayout(modemGrid,[1 5],'ColumnWidth',{76,56,56,44,'1x'}, ...
    'ColumnSpacing',4,'Padding',[0 0 0 0],'BackgroundColor',C.white);
uilabel(modemInputs,'Text','净速率 Mb/s','FontColor',ink);
modemRate = uieditfield(modemInputs,'numeric','Value',1,'Limits',[0 Inf], ...
    'LowerLimitInclusive','off','Tag','uwld_replay_modem_rate','ValueChangedFcn',@(~,~) update_modem(), ...
    'Tooltip','每秒传输的信息位数，初值取自案例。接收带宽随采样率折算。');
uilabel(modemInputs,'Text','每帧块数','FontColor',ink);
modemBlocks = uieditfield(modemInputs,'numeric','Value',1,'Limits',[1 1000], ...
    'RoundFractionalValues','on','ValueDisplayFormat','%.0f','Tag','uwld_replay_modem_blocks', ...
    'ValueChangedFcn',@(~,~) update_modem(), ...
    'Tooltip',['每个有效帧独立发送的信息块数。每块信息位：未编码与 Turbo 1024、RS 1784、' ...
    'LDPC 32400。块数越多统计越准、用时越长，不能超过一帧时长内能传的块数。']);
modemButton = uibutton(modemInputs,'Text','计算四种对准方法','Tag','uwld_replay_modem_run', ...
    'ButtonPushedFcn',@calculate_modem,'BackgroundColor',accent,'FontColor',C.white, ...
    'Tooltip',['每帧的信道由所选孔径在该帧收到的弹道光与散射光构成，散射光按静态 MC 的到达时延展开；' ...
    '接收端已知每帧信道，不计导频开销。四种对准方法共用同一组信息位与噪声。']);
modemTable = uitable(modemGrid,'Tag','uwld_replay_modem_stats','RowName',{}, ...
    'ColumnName',{'方法','有效帧','译码前 BER','译码后 BER','含错块'}, ...
    'ColumnWidth',{'5x','3x','4x','4x','4x'},'Data',cell(0,5), ...
    'BackgroundColor',[C.white; C.panel]);
modemStatus = uilabel(modemGrid,'Text','','Tag','uwld_replay_modem_status','FontColor',ink);
replayFooter = uigridlayout(layout,[1 2],'ColumnWidth',{'1x',0}, ...
    'Padding',[0 0 0 0],'ColumnSpacing',6,'BackgroundColor',C.panel);
status = uilabel(replayFooter,'Tag','uwld_replay_status','FontColor',ink, ...
    'Text','正在准备回放。');
stopReplay = uibutton(replayFooter,'Text','停止计算','Tag','uwld_replay_stop', ...
    'Visible','off','Enable','off','ButtonPushedFcn',@stop_compute);
set(findall(layout,'-property','FontName'),'FontName',C.font);
set(findall(layout,'Type','uiaxes'),'Color',C.white,'XColor',C.mute,'YColor',C.mute, ...
    'GridColor',C.mute,'GridAlpha',0.18);
angle = linspace(0,2*pi,241);
if isempty(current_case)
    load_sequence();
else
    load_sequence(current_case.folder,current_case);
end

    function widget = choice(col,label,items,values,selected,key,callback)
        position(uilabel(controls,'Text',label,'FontColor',ink),1,col);
        widget = uidropdown(controls,'Items',items,'ItemsData',values,'Value',selected, ...
            'Tag',['uwld_replay_' key],'ValueChangedFcn',callback);
        position(widget,2,col);
    end

    function import_case(~,~)
        if busy, return; end
        startFolder = caseFolder;
        if strlength(startFolder)==0
            startFolder = fullfile(fileparts(mfilename('fullpath')),'结果');
        end
        folder = uigetdir(startFolder,'选择接收回放的仿真结果目录');
        if ~isequal(folder,0), load_sequence(string(folder)); end
    end

    function load_sequence(folder,initial)
        if busy, return; end
        busy = true;
        enable_controls(false);
        window.Pointer = 'watch';
        status.Text = '正在准备相机帧和孔径功率…';
        release = onCleanup(@finish_load); %#ok<NASGU>
        drawnow limitrate nocallbacks
        try
            newRuns = caseRuns;
            newFolder = caseFolder;
            newLevel = level.Value;
            newSeed = seed.Value;
            newDose = dose.Value;
            newFrame = frame.Value;
            newRadius = radius.Value;
            if nargin==2
                newRuns = initial.runs;
                newFolder = folder;
                currentRun = newRuns{initial.run_index};
                newLevel = currentRun.parameters.subharmonic_levels;
                newSeed = currentRun.wave_seeds(initial.seed_index);
                newDose = initial.dose;
                newFrame = initial.frame;
            elseif nargin==1
                newFolder = folder;
                newFrame = 1;
                newRadius = 1;
                newRuns = uwld_load_results(folder);
                newLevel = newRuns{1}.parameters.subharmonic_levels;
                newSeed = newRuns{1}.wave_seeds(1);
            end
            if isempty(newRuns)
                levels = exampleLevels;
                seeds = exampleSeeds;
                data = uwld_receiver_session(newLevel,newSeed,newDose,IncludeProtected=true,ComputeOOK=false);
                newReceiver = uwld_receiver_settings();
                newLink = uwld_link_settings();
                caption = "6F 仿真归档 · 5 m · 532 nm";
                path = data.source.folder;
                newRun = [];
                newSeedIndex = [];
            else
                levels = cellfun(@(r)r.parameters.subharmonic_levels,newRuns);
                run = newRuns{find(levels==newLevel,1)};
                seeds = run.wave_seeds(:).';
                if ~ismember(newSeed,seeds), newSeed = seeds(1); end
                newRun = run;
                newSeedIndex = find(seeds==newSeed,1);
                data = uwld_receiver_session(run,newSeedIndex,newDose,IncludeProtected=true,ComputeOOK=false);
                newReceiver = uwld_receiver_settings(run.parameters);
                newLink = uwld_link_settings(run.parameters);
                physics = sprintf('%.6g m · %.6g nm',run.parameters.distance_m,run.parameters.wavelength_m*1e9);
                if strlength(newFolder)==0
                    caption = '本次运行 · '+string(physics);
                else
                    [~,folderName,ext] = fileparts(regexprep(newFolder,'[\\/]+$',''));
                    folderName = folderName+ext;
                    if strlength(folderName)>36, folderName = extractBefore(folderName,36)+"…"; end
                    caption = '已载入 · '+string(physics)+' · '+folderName;
                end
                path = newFolder;
            end
            choices = protectedIndex;
            if any(data.included), choices = 1:protectedIndex; end
            selectedMethod = method.Value;
            if ~ismember(selectedMethod,choices), selectedMethod = protectedIndex; end
            % 小算例保持自动回放。大算例先显示相机与功率，已有结果可独立切帧。
            bitsPerFrame = floor(newReceiver.bit_rate/data.fps);
            groups = size(data.power_w,2)*nnz(data.included) + nnz(data.protected.included);
            if bitsPerFrame*groups*numel(data.radii_m)<=32e6
                data = attach_ook(data,newReceiver);
            end
            % 更新控件前先完成数据验证，以便载入失败时仍可查看原案例。
            update_choices(level,compose('%g 级',levels),levels,newLevel);
            update_choices(seed,string(seeds),seeds,newSeed);
            dose.Value = newDose;
            nRadii = numel(data.radii_m);
            update_choices(radius,compose('%g mm',1000*data.radii_m),1:nRadii,min(newRadius,nRadii));
            update_choices(method,methodNames(choices),choices,selectedMethod);
            session = data;
            receiver = newReceiver;
            receiverNoise.Value = receiver.decision_noise_rms_a*1e6;
            update_frame_limits(newFrame);
            ldpcKey = [];
            ldpcResult = [];
            modemKey = [];
            modemResult = [];
            modemChannel = [];
            sessionRun = newRun;
            sessionSeedIndex = newSeedIndex;
            caseRate = receiver.bit_rate;
            if caseRate~=modemCaseRate
                modemRate.Value = caseRate/1e6;
                modemCaseRate = caseRate;
            end
            % 调制与编码的初值取自案例；同一案例内在本页的改动保留。
            caseLink = newLink;
            linkKey = caseLink.modulation+"|"+caseLink.fec;
            if linkKey~=modemCaseLink
                modemMode.Value = char(caseLink.modulation);
                modemFec.Value = char(caseLink.fec);
                modemCaseLink = linkKey;
            end
            caseRuns = newRuns;
            caseFolder = newFolder;
            set_power_curves();
            show_frame();
            sourceLabel.Text = caption;
            sourceLabel.Tooltip = path;
            show_receiver_settings();
        catch err
            if ~isempty(session)
                level.Value = session.level;
                seed.Value = session.seed;
                dose.Value = char(session.dose);
            end
            status.Text = ['载入失败。' err.message];
            status.Tooltip = status.Text;
            if strcmp(window.Visible,'on'), uialert(window,err.message,'接收回放载入失败'); end
        end
    end

    function finish_load()
        busy = false;
        if isvalid(layout)
            window.Pointer = 'arrow';
            if strcmp(stopReplay.Visible,'on')
                stopReplay.Enable = 'off';
                stopReplay.Visible = 'off';
                replayFooter.ColumnWidth = {'1x',0};
                show_receiver_settings();
            end
            enable_controls(true);
        end
    end

    function update_choices(widget,items,ids,value)
        widget.Items = cellstr(items(:));
        widget.ItemsData = ids;
        widget.Value = value;
    end

    function enable_controls(on)
        dataInputs = {level,seed,dose};
        if ~isempty(importButton), dataInputs{end+1} = importButton; end
        for k = 1:numel(dataInputs)
            item = dataInputs{k};
            item.Enable = matlab.lang.OnOffSwitchState(on);
        end
        viewInputs = {frame,slider,back,next,method,radius,fullView,receiverNoise, ...
            modemMode,modemFec,modemRate,modemBlocks};
        for k = 1:numel(viewInputs)
            item = viewInputs{k};
            item.Enable = matlab.lang.OnOffSwitchState(on && ~isempty(session));
        end
        if on && ~isempty(session)
            active = stream_for(method.Value);
            receiverNoise.Enable = matlab.lang.OnOffSwitchState( ...
                strcmp(receiver.noise_model,'equivalent'));
            radius.Enable = matlab.lang.OnOffSwitchState(numel(session.radii_m)>1);
            slider.Enable = matlab.lang.OnOffSwitchState(nnz(active.included)>1);
            frame.Enable = slider.Enable;
            update_arrows();
        end
        update_ook_button();
        update_ldpc();
        update_modem();
    end

    function change_noise(~,~)
        if busy || isempty(session) || strcmp(receiver.noise_model,'physical'), return; end
        nextReceiver = receiver;
        nextReceiver.decision_noise_rms_a = receiverNoise.Value*1e-6;
        try
            updated = session;
            if ~isempty(session.protected.ook), updated = attach_ook(session,nextReceiver); end
            session = updated;
            receiver = nextReceiver;
            ldpcKey = [];
            ldpcResult = [];
            modemKey = [];
            modemResult = [];
            show_receiver_settings();
            show_frame();
        catch err
            receiverNoise.Value = receiver.decision_noise_rms_a*1e6;
            status.Text = err.message;
        end
    end

    function run_ook(~,~)
        if busy || isempty(session) || ~isempty(session.protected.ook), return; end
        busy = true;
        enable_controls(false);
        release = onCleanup(@finish_load);
        prepare_compute('未编码 OOK',counts);
        try
            session = attach_ook(session,receiver,@(x) replay_progress(x,'未编码 OOK',counts),true);
            show_frame();
        catch err
            clear release
            if isvalid(layout), counts.Text = err.message; end
        end
    end

    function update_ook_button()
        pending = ~isempty(session) && isempty(session.protected.ook);
        ookButton.Visible = matlab.lang.OnOffSwitchState(pending);
        ookButton.Enable = matlab.lang.OnOffSwitchState(pending && ~busy);
        ookFooter.ColumnWidth = {'1x',110*pending};
    end

    function show_receiver_settings()
        c = receiver;
        if strcmp(c.noise_model,'physical')
            noise_text = sprintf('物理噪声 · %.4g MHz · APD M=%.4g', ...
                c.noise_bandwidth_hz/1e6,c.apd_gain);
        else
            noise_text = sprintf('噪声 %.3g µA RMS',c.decision_noise_rms_a*1e6);
        end
        status.Text = sprintf('相机 %g 帧/s · OOK %.3g Mb/s · %s · 响应度 %.3g A/W · 耦合 %.3g', ...
            session.fps,c.bit_rate*1e-6,noise_text,c.responsivity_a_w,c.coupling);
        status.Tooltip = status.Text;
    end

    function calculate_ldpc(~,~)
        if busy || isempty(session), return; end
        key = [method.Value radius.Value];
        busy = true;
        enable_controls(false);
        release = onCleanup(@finish_load);
        prepare_compute('LDPC 1/2',ldpcStatus);
        try
            [active,mi] = stream_for(key(1));
            o = uwld_replay_ook_ldpc(active.power_w(:,mi,key(2)), ...
                session.frame0,session.seed,active.included,session.fps,session.input_w, ...
                '1/2',receiver,@(x) replay_progress(x,'LDPC 1/2',ldpcStatus));
            ldpcResult = o;
            ldpcKey = key;
            clear release
        catch err
            clear release
            if isvalid(layout)
                ldpcStatus.Text = err.message;
                ldpcStatus.Tooltip = err.message;
            end
        end
    end

    function update_ldpc()
        ldpcButton.Enable = 'off';
        if isempty(session), return; end
        key = [method.Value radius.Value];
        ldpcSelection.Text = sprintf('半径 %g mm · %s', ...
            session.radii_m(key(2))*1e3,methodNames{key(1)});
        [active,mi] = stream_for(key(1));
        maskLabel = frame_scope(key(1));
        if isequal(key,ldpcKey)
            o = ldpcResult;
            uncoded = {'未编码 OOK','—','待计算 OOK'};
            if ~isempty(active.ook)
                uncoded(2:3) = {sprintf('%.4g',active.ook.total_ber(mi,key(2))), ...
                    sprintf('%d / %d',active.ook.total_errors(mi,key(2)),active.ook.total_payload_bits)};
            end
            ldpcTable.Data = [uncoded; {
                '译码前硬判决',sprintf('%.4g',o.total_ber_uncoded), ...
                    sprintf('%d / %d',o.total_errors_uncoded,o.config.coded_bits);
                '译码后信息比特',sprintf('%.4g',o.total_ber_ldpc), ...
                    sprintf('%d / %d',o.total_errors_ldpc,o.config.info_bits);
                '含误码的码字',sprintf('%.3g%%',100*o.codeword_failures/o.config.codewords), ...
                    sprintf('%d / %d',o.codeword_failures,o.config.codewords)}];
            if o.codeword_failures==o.config.codewords
                ldpcStatus.Text = sprintf('%d 个%s · 本轮全部码字含误码',nnz(o.included),maskLabel);
            else
                ldpcStatus.Text = sprintf('%d 个%s · 净信息速率 %.3g Mb/s', ...
                    nnz(o.included),maskLabel,o.info_rate_bps*1e-6);
            end
        else
            ldpcTable.Data = cell(0,3);
            if (floor(receiver.bit_rate/session.fps)-receiver.pilot_bits)*nnz(active.included) < 64800
                ldpcStatus.Text = '有效帧的载荷不足一个 64,800 位码字。';
            else
                ldpcStatus.Text = '使用当前案例逐帧孔径功率。';
                ldpcButton.Enable = matlab.lang.OnOffSwitchState(~busy);
            end
        end
        ldpcStatus.Tooltip = ldpcStatus.Text;
    end

    function settings = modem_settings()
        settings = struct('radius',radius.Value,'mode',string(modemMode.Value), ...
            'fec',string(modemFec.Value),'rate_bps',modemRate.Value*1e6,'blocks',modemBlocks.Value);
    end


    function ch = replay_channel()
        if isempty(sessionRun)
            % 6F 归档没有散射到达记录：散射光按零时延，弹道光与散射光不必分开。
            ch = struct('ballistic_w',session.power_w,'scatter_w',zeros(size(session.power_w)), ...
                'protected_ballistic_w',session.protected.power_w, ...
                'protected_scatter_w',zeros(size(session.protected.power_w)), ...
                'delay',{cell(1,numel(session.radii_m))});
        else
            ch = uwld_replay_channel(sessionRun,sessionSeedIndex,session);
        end
    end

    function calculate_modem(~,~)
        if busy || isempty(session), return; end
        settings = modem_settings();
        busy = true;
        enable_controls(false);
        release = onCleanup(@finish_load);
        prepare_compute('调制与编码',modemStatus);
        try
            if isempty(modemChannel), modemChannel = replay_channel(); end
            a = settings.radius;

            seedValue = mod(671281+session.seed,2^32);
            delay = modemChannel.delay{a};
            common = 3*nnz(session.included);
            guarded = nnz(session.protected.included);
            share = [common guarded]/(common+guarded);
            started = tic;
            shared = [];
            if common>0
                shared = uwld_replay_modem(modemChannel.ballistic_w(:,:,a), ...
                    modemChannel.scatter_w(:,:,a),session.frame0,seedValue,session.included, ...
                    session.fps,session.input_w,receiver,settings.mode,settings.fec, ...
                    settings.rate_bps,settings.blocks,ScatterDelay=delay,Ofdm=caseLink.ofdm, ...
                    Progress=@(x) replay_progress(share(1)*x,'调制与编码',modemStatus));
            end
            guardedResult = [];
            if guarded>0
                guardedResult = uwld_replay_modem(modemChannel.protected_ballistic_w(:,:,a), ...
                    modemChannel.protected_scatter_w(:,:,a),session.frame0,seedValue, ...
                    session.protected.included,session.fps,session.input_w,receiver, ...
                    settings.mode,settings.fec,settings.rate_bps,settings.blocks, ...
                    ScatterDelay=delay,Ofdm=caseLink.ofdm, ...
                    Progress=@(x) replay_progress(share(1)+share(2)*x,'调制与编码',modemStatus));
            end
            modemResult = struct('shared',shared,'protected',guardedResult, ...
                'elapsed_s',toc(started),'seed',seedValue);
            modemKey = settings;
            clear release
        catch err
            clear release
            if isvalid(layout)
                modemStatus.Text = err.message;
                modemStatus.Tooltip = err.message;
            end
        end
    end

    function prepare_compute(name,label)
        stopRequested = false;
        progressTick = [];
        replayFooter.ColumnWidth = {'1x',100};
        stopReplay.Visible = 'on';
        stopReplay.Enable = 'on';
        label.Text = ['正在计算 ' name ' · 0%'];
        status.Text = label.Text;
        drawnow nocallbacks
    end

    function stop_compute(~,~)
        stopRequested = true;
        stopReplay.Enable = 'off';
        status.Text = '正在停止当前回放计算…';
    end

    function replay_progress(fraction,name,label)
        if stopRequested || ~isvalid(layout)
            error('UWLD:ReplayCancelled','已停止本次回放计算。');
        end
        if isempty(progressTick) || toc(progressTick)>=0.15 || fraction==1
            label.Text = sprintf('正在计算 %s · %d%%',name,floor(100*fraction));
            status.Text = label.Text;
            drawnow limitrate
            progressTick = tic;
            if stopRequested || ~isvalid(layout)
                error('UWLD:ReplayCancelled','已停止本次回放计算。');
            end
        end
    end

    function update_modem()
        modemButton.Enable = 'off';
        if isempty(session)
            modemTable.Data = cell(0,5);
            modemStatus.Text = '';
            modemStatus.Tooltip = '';
            return
        end
        settings = modem_settings();
        if ~isempty(modemResult) && isequal(settings,modemKey)
            show_modem_result(settings);
            return
        end
        modemTable.Data = cell(0,5);
        count = (3*nnz(session.included)+nnz(session.protected.included))*settings.blocks;
        modemStatus.Text = sprintf('半径 %g mm · 将回放 %d 个信息块', ...
            session.radii_m(settings.radius)*1e3,count);
        modemStatus.Tooltip = modemStatus.Text;
        modemButton.Enable = matlab.lang.OnOffSwitchState(~busy);
    end

    function show_modem_result(settings)
        x = modemResult;
        data = cell(numel(methodNames),5);
        for j = 1:numel(methodNames)
            data(j,:) = {methodNames{j},'0','—','—','—'};
            o = x.shared;
            idx = j;
            if j==protectedIndex
                o = x.protected;
                idx = 1;
            end
            if isempty(o) || o.frame_count(idx)==0, continue; end
            data(j,2:5) = {sprintf('%d',o.frame_count(idx)),sprintf('%.3g',o.coded_ber(idx)), ...
                sprintf('%.3g',o.ber(idx)), ...
                sprintf('%d / %d',o.total_block_errors(idx),o.block_count(idx))};
        end
        modemTable.Data = data;
        o = x.shared;
        if isempty(o), o = x.protected; end
        fecLabel = modemFec.Items{strcmp(modemFec.ItemsData,settings.fec)};
        modemStatus.Text = sprintf('%s · %s · 半径 %g mm · 用时 %.1f s',o.modulation,fecLabel, ...
            session.radii_m(settings.radius)*1e3,x.elapsed_s);
        detail = sprintf(['净速率 %.4g Mb/s · 线路 %.4g Mb/s · 采样 %.4g MS/s · 噪声带宽为案例的 %.4g 倍\n' ...
            '每帧 %d 块（一帧最多 %d 块）· 发射均值 %.4g mW · 峰值 %.4g mW'], ...
            o.net_rate_bps/1e6,o.line_rate_bps/1e6,o.sample_rate_hz/1e6,o.noise_bandwidth_ratio, ...
            o.blocks_per_frame,o.block_capacity_per_frame,1e3*o.tx_mean_w,1e3*o.tx_peak_w);
        if o.scatter_delay.arrivals>0
            detail = sprintf('%s\n散射到达 %d 个 · RMS 时延 %.3g ns',detail, ...
                o.scatter_delay.arrivals,1e9*o.scatter_delay.rms_delay_s);
        end
        if strlength(o.baseband)>0, detail = sprintf('%s\n%s',detail,o.baseband); end
        modemStatus.Tooltip = sprintf('%s\n%s\n通信种子 %u（671281 + 波动种子）',detail,o.scope,x.seed);
    end

    function set_power_curves()
        nRadii = numel(session.radii_m);
        second = matlab.lang.OnOffSwitchState(nRadii==2);
        powerAxes(2).Visible = second;
        set(powerLines(:,2),'Visible',second);
        markers(2).Visible = second;
        if nRadii==2
            powerGrid.RowHeight = {'1x','1x'};
            xlabel(powerAxes(1),'');
            powerPanel.Title = '两个孔径的接收功率';
        else
            powerGrid.RowHeight = {'1x',0};
            powerPanel.Title = '孔径接收功率';
        end
        xlabel(powerAxes(nRadii),'信道时间 (s)');
        allTimes = session.time_s(session.included | session.protected.included);
        span = allTimes([1,end]);
        if span(1)==span(2), span = span+[-.5 .5]/session.fps; end
        for ai = 1:nRadii
            title(powerAxes(ai),sprintf('半径 %g mm',session.radii_m(ai)*1e3));
            for j = 1:numel(methodNames)
                [stream,mi] = stream_for(j);
                y = 1e6*stream.power_w(:,mi,ai);
                y(~stream.included) = NaN;
                lineMarker = 'none';
                if nnz(stream.included)==1, lineMarker = 'o'; end
                set(powerLines(j,ai),'XData',session.time_s,'YData',y,'Marker',lineMarker);
            end
            xlim(powerAxes(ai),span);
        end
        % One camera colour scale across frames permits direct brightness comparison.
        lim = double([min(session.camera_e,[],'all'),max(session.camera_e,[],'all')]);
        if lim(2)>lim(1), clim(sceneAx,lim); end
    end

    function select_view(varargin)
        if ~busy && ~isempty(session)
            update_frame_limits(frame.Value);
            show_frame();
        end
    end

    function update_frame_limits(requestedFrame)
        active = stream_for(method.Value);
        valid = find(active.included);
        limits = [valid(1),max(valid(end),valid(1)+1)];
        frame.Limits = limits;
        slider.Limits = limits;
        [~,nearest] = min(abs(requestedFrame-valid));
        frame.Value = valid(nearest);
        slider.Enable = matlab.lang.OnOffSwitchState(numel(valid)>1);
        frame.Enable = slider.Enable;
    end

    function [stream,idx] = stream_for(methodId)
        stream = session;
        idx = methodId;
        if methodId==protectedIndex
            stream = session.protected;
            idx = 1;
        end
    end

    function label = frame_scope(methodId)
        label = '共同有效帧';
        if methodId==protectedIndex, label = '滤波保护有效帧'; end
    end

    function data = attach_ook(data,settings,progress,useParallel)
        if nargin<3, progress = @(~) []; end
        if nargin<4, useParallel = false; end
        shared = size(data.power_w,2)*nnz(data.included);
        share = shared/(shared+nnz(data.protected.included));
        if shared>0
            data.ook = calculate_ook(data,data,settings,@(x) progress(share*x),useParallel);
        end
        data.protected.ook = calculate_ook(data,data.protected,settings, ...
            @(x) progress(share+(1-share)*x),useParallel);
    end

    function o = calculate_ook(data,stream,settings,progress,useParallel)
        o = uwld_replay_ook(stream.power_w,data.frame0,data.seed, ...
            stream.included,data.fps,data.input_w,settings,progress,useParallel);
    end

    function set_frame(src,~)
        if busy || isempty(session), return; end
        active = stream_for(method.Value);
        valid = find(active.included);
        [~,idx] = min(abs(src.Value-valid));
        frame.Value = valid(idx);
        show_frame();
    end

    function step(direction)
        if busy || isempty(session), return; end
        active = stream_for(method.Value);
        valid = find(active.included);
        idx = find(valid==frame.Value,1)+direction;
        frame.Value = valid(min(max(idx,1),numel(valid)));
        show_frame();
    end

    function pick_time(ax,~)
        if busy || isempty(session), return; end
        active = stream_for(method.Value);
        valid = find(active.included);
        point = ax.CurrentPoint;
        [~,idx] = min(abs(session.time_s(valid)-point(1,1)));
        frame.Value = valid(idx);
        show_frame();
    end

    function update_arrows()
        active = stream_for(method.Value);
        valid = find(active.included);
        back.Enable = matlab.lang.OnOffSwitchState(frame.Value > valid(1));
        next.Enable = matlab.lang.OnOffSwitchState(frame.Value < valid(end));
    end

    function show_frame()
        f = frame.Value;
        m = method.Value;
        a = radius.Value;
        slider.Value = f;
        update_arrows();
        axisMm = session.camera_axis_m*1e3;
        fieldEdges = [axisMm(1),axisMm(end)] + [-1 1]*abs(axisMm(2)-axisMm(1))/2;
        set(spot,'CData',session.camera_e(:,:,f),'XData',axisMm([1 end]),'YData',axisMm([1 end]));
        ref = 1e3*session.truth_xy_m(f,:);
        [active,mi] = stream_for(m);
        xy = 1e3*active.command_xy_m(f,:,mi);
        r = 1e3*session.radii_m(a);
        viewName = '全窗';
        if ~fullView.Value
            half = max([4.5,abs(xy)+r+.35,abs(ref)+.35]);
            fieldEdges = [max(fieldEdges(1),-half),min(fieldEdges(end),half)];
            viewName = '局部';
        end
        xlim(sceneAx,fieldEdges); ylim(sceneAx,fieldEdges);
        set(target,'XData',ref(1),'YData',ref(2));
        set(command,'XData',xy(1),'YData',xy(2));
        set(circle,'XData',xy(1)+r*cos(angle),'YData',xy(2)+r*sin(angle));
        title(sceneAx,sprintf('%s · 第 %d 帧 · %.4g s · %s',viewName,f,session.time_s(f),methodNames{m}));
        sceneNote.Tooltip = sprintf('光斑中心（无噪整窗质心）(%.3f, %.3f) mm，指令位置 (%.3f, %.3f) mm。', ...
            ref(1),ref(2),xy(1),xy(2));
        for ai = 1:numel(session.radii_m), markers(ai).Value = session.time_s(f); end
        show_ook_frame(active.ook,f,mi,a,m);
        frameStats.Text = sprintf('半径 %g mm · %s · 本帧指向误差 %.1f µm', ...
            r,methodNames{m},1e3*hypot(ref(1)-xy(1),ref(2)-xy(2)));
        values = cell(numel(methodNames),5);
        for j = 1:numel(methodNames)
            [stream,idx] = stream_for(j);
            values(j,:) = {methodNames{j},'—','—','—','—'};
            if stream.included(f)
                values{j,2} = sprintf('%.3f',1e6*stream.power_w(f,idx,a));
                if ~isempty(stream.ook)
                    values(j,3:4) = {sprintf('%d',stream.ook.errors(f,idx,a)), ...
                        sprintf('%.4g',stream.ook.ber(f,idx,a))};
                end
            end
            if ~isempty(stream.ook), values{j,5} = sprintf('%.4g',stream.ook.total_ber(idx,a)); end
        end
        stats.Data = values;
        update_ook_button();
        update_ldpc();
        update_modem();
    end

    function show_ook_frame(o,f,mi,a,m)
        if isempty(o)
            set([bitLine,rxLine,decision,bad],'XData',NaN,'YData',NaN);
            threshold.Visible = 'off';
            counts.Text = '相机与功率可直接回放。点击「计算 OOK」生成波形和全段 BER。';
            return
        end
        threshold.Visible = 'on';
        sample = o.preview;
        centers = sample.bit_time_us(:);
        delta = centers(2)-centers(1);
        bitEdges = [centers-delta/2;centers(end)+delta/2];
        bits = double(sample.tx_bit(:,f));
        set(bitLine,'XData',bitEdges,'YData',[bits;bits(end)]);
        xlim(bitAx,bitEdges([1 end])); xlim(waveAx,bitEdges([1 end]));
        amps = 1e6*double(sample.decision_a(:,f,mi,a));
        wrong = logical(sample.error(:,f,mi,a));
        set(rxLine,'XData',sample.sample_time_us,'YData',1e6*double(sample.rx_a(:,f,mi,a)));
        set(decision,'XData',centers,'YData',amps);
        threshold.Value = 1e6*o.threshold_a(f,mi,a);
        set(bad,'XData',centers(wrong),'YData',amps(wrong));
        counts.Text = sprintf('本帧 %d 个数据比特；图中 %d 个比特判错 %d 个。本方式累计 %d 个%s。', ...
            o.payload_bits,numel(bits),nnz(wrong),nnz(o.included),frame_scope(m));
    end
end

function position(widget,row,col)
widget.Layout.Row = row;
widget.Layout.Column = col;
end
