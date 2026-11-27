function view = uwld_receiver_replay(parent)
% 将案例的相机光斑、孔径接收功率和 OOK 数据关联到同一时间。
% 传入结果子页时内嵌。传入 on/off 时返回独立窗口。
if nargin == 0, parent = 'on'; end
ink = [.12 .23 .30];
accent = [.02 .40 .43];
colors = [.23 .35 .58; .74 .33 .09; .02 .46 .40];
styles = {'-','--','-.'};
methodNames = {'固定在光轴','沿用上一帧','匀速预测'};
session = [];
caseRuns = {};
caseFolder = "";
exampleLevels = [0 3 6];
exampleSeeds = 638000:638004;
busy = false;

embedded = isa(parent,'matlab.ui.container.Tab');
if embedded
    window = ancestor(parent,'figure');
else
    screen = get(groot,'ScreenSize');
    w = min(1320,screen(3)-36);
    h = min(835,screen(4)-94);
    window = uifigure('Name','UWLD · 接收端联合回放','Visible',parent, ...
        'Tag','uwld_receiver_replay','Color',[.95 .97 .98], ...
        'Position',[max(1,round((screen(3)-w)/2)),max(30,round((screen(4)-h)/2)),w,h]);
    parent = window;
end
layout = uigridlayout(parent,[5 1],'RowHeight',{28,51,'1.1x','1x',22}, ...
    'RowSpacing',6,'Padding',[8 6 8 6]);
view = window;
if embedded, view = layout; end
sourceBar = uigridlayout(layout,[1 2],'ColumnWidth',{'1x',96}, ...
    'Padding',[0 0 0 0]);
sourceLabel = uilabel(sourceBar,'Text','6F 仿真归档 · 5 m · 532 nm', ...
    'Tag','uwld_replay_source','FontColor',ink,'FontWeight','bold');
importButton = uibutton(sourceBar,'Text','载入案例','Tag','uwld_replay_import', ...
    'Tooltip','选择包含 MATLAB 或兼容 Python 仿真结果的目录。', ...
    'ButtonPushedFcn',@import_case);
controls = uigridlayout(layout,[2 8],'RowHeight',{18,27}, ...
    'ColumnWidth',{86,106,78,120,93,82,'1x',82}, ...
    'RowSpacing',2,'Padding',[0 0 0 0]);
level = choice(1,'子谐波',{'0 级','3 级','6 级'},exampleLevels,6, ...
    'level',@(~,~)load_sequence());
seed = choice(2,'波动种子',cellstr(string(exampleSeeds)),exampleSeeds,638004, ...
    'seed',@(~,~)load_sequence());
dose = choice(3,'相机信号',{'高','中','低'},{'high','medium','low'},'medium', ...
    'dose',@(~,~)load_sequence());
method = choice(4,'对准方法',methodNames,1:3,3,'method',@select_view);
radius = choice(5,'接收半径',{'0.55 mm','3 mm'},1:2,1,'radius',@select_view);
position(uilabel(controls,'Text','第几帧','FontColor',ink),1,6);
frame = uispinner(controls,'Tag','uwld_replay_frame','Limits',[3 100], ...
    'Value',50,'RoundFractionalValues','on','Step',1,'ValueChangedFcn',@set_frame, ...
    'Tooltip','从 1 开始计帧。三种对准方法使用共同有效帧。');
position(frame,2,6);
position(uilabel(controls,'Text','沿时间轴选帧','FontColor',ink),1,7);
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
scenePanel = uipanel(top,'Title','接收平面上的相机观测','FontWeight','bold');
sceneGrid = uigridlayout(scenePanel,[2 1],'RowHeight',{'1x',21}, ...
    'RowSpacing',1,'Padding',[4 2 4 1]);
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
    'Padding',[3 0 3 0],'ColumnSpacing',3);
sceneNote = uilabel(sceneFooter,'Text','粉 + 无噪光心    白 × 指令    白圈 孔径', ...
    'HorizontalAlignment','center','FontColor',ink);
fullView = uicheckbox(sceneFooter,'Text','显示全窗','Tag','uwld_replay_fullview', ...
    'Tooltip','局部视图围绕光轴和指令孔径。', ...
    'ValueChangedFcn',@select_view);

powerPanel = uipanel(top,'Title','双孔径接收功率 · 单击曲线区域可跳帧','FontWeight','bold');
powerGrid = uigridlayout(powerPanel,[2 1],'RowHeight',{'1x','1x'}, ...
    'RowSpacing',1,'Padding',[4 3 6 1]);
powerAxes = gobjects(2,1);
powerLines = gobjects(3,2);
markers = gobjects(2,1);
for axisIndex = 1:2
    ax = uiaxes(powerGrid,'Tag',sprintf('uwld_replay_power%d',axisIndex));
    powerAxes(axisIndex) = ax;
    hold(ax,'on'); grid(ax,'on');
    for traceIndex = 1:3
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
wavePanel = uipanel(bottom,'Title','OOK 接收与判决 · 导频后的前 24 个数据比特', ...
    'FontWeight','bold');
waveGrid = uigridlayout(wavePanel,[2 1],'RowHeight',{45,'1x'}, ...
    'RowSpacing',0,'Padding',[3 0 6 1]);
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

statsPanel = uipanel(bottom,'Title','当前孔径的三种对准方法','FontWeight','bold');
statsGrid = uigridlayout(statsPanel,[3 1],'RowHeight',{30,'1x',47}, ...
    'Padding',[7 3 7 3],'RowSpacing',3);
frameStats = uilabel(statsGrid,'Text','','Tag','uwld_replay_selected','FontColor',ink, ...
    'FontWeight','bold','WordWrap','on');
stats = uitable(statsGrid,'Tag','uwld_replay_stats','RowName',{}, ...
    'ColumnName',{'方法','本帧 µW','本帧错数','本帧 BER','全段 BER'}, ...
    'ColumnWidth',{'auto','auto','auto','auto','auto'},'Data',cell(0,5));
counts = uilabel(statsGrid,'Text','','WordWrap','on','FontColor',ink);
status = uilabel(layout,'Tag','uwld_replay_status','FontColor',ink, ...
    'Text','正在读取 5 m 归档。');
angle = linspace(0,2*pi,241);
load_sequence();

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

    function load_sequence(folder)
        if busy, return; end
        busy = true;
        enable_controls(false);
        window.Pointer = 'watch';
        status.Text = '正在读取案例，计算接收功率与 OOK 判决…';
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
            if nargin>0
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
                data = uwld_receiver_session(newLevel,newSeed,newDose);
                caption = "6F 仿真归档 · 5 m · 532 nm";
                path = data.source.folder;
            else
                levels = cellfun(@(r)r.parameters.subharmonic_levels,newRuns);
                run = newRuns{find(levels==newLevel,1)};
                seeds = run.wave_seeds(:).';
                if ~ismember(newSeed,seeds), newSeed = seeds(1); end
                data = uwld_receiver_session(run,find(seeds==newSeed,1),newDose);
                [~,folderName,ext] = fileparts(regexprep(newFolder,'[\\/]+$',''));
                folderName = folderName+ext;
                if strlength(folderName)>36, folderName = extractBefore(folderName,36)+"…"; end
                caption = sprintf('已载入 · %.6g m · %.6g nm · %s', ...
                    run.parameters.distance_m,run.parameters.wavelength_m*1e9,folderName);
                path = newFolder;
            end
            valid = find(data.included);
            assert(~isempty(valid),'该案例没有可用于联合回放的帧。');
            % 更新控件前先完成计算，以便载入失败时仍可查看原案例。
            update_choices(level,compose('%g 级',levels),levels,newLevel);
            update_choices(seed,string(seeds),seeds,newSeed);
            dose.Value = newDose;
            nRadii = numel(data.radii_m);
            update_choices(radius,compose('%g mm',1000*data.radii_m),1:nRadii,min(newRadius,nRadii));
            limits = [valid(1),max(valid(end),valid(1)+1)];
            frame.Limits = limits;
            slider.Limits = limits;
            [~,nearest] = min(abs(newFrame-valid));
            frame.Value = valid(nearest);
            session = data;
            caseRuns = newRuns;
            caseFolder = newFolder;
            set_power_curves(valid);
            show_frame();
            sourceLabel.Text = caption;
            sourceLabel.Tooltip = path;
            status.Text = sprintf('相机 %g 帧/s · 未编码 OOK 1 Mb/s · 三种对准方法共用发送比特与电流噪声',session.fps);
            status.Tooltip = status.Text;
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
            enable_controls(true);
        end
    end

    function update_choices(widget,items,ids,value)
        widget.Items = cellstr(items(:));
        widget.ItemsData = ids;
        widget.Value = value;
    end

    function enable_controls(on)
        dataInputs = {level,seed,dose,importButton};
        for k = 1:numel(dataInputs)
            item = dataInputs{k};
            item.Enable = matlab.lang.OnOffSwitchState(on);
        end
        viewInputs = {frame,slider,back,next,method,radius,fullView};
        for k = 1:numel(viewInputs)
            item = viewInputs{k};
            item.Enable = matlab.lang.OnOffSwitchState(on && ~isempty(session));
        end
        if on && ~isempty(session)
            radius.Enable = matlab.lang.OnOffSwitchState(numel(session.radii_m)>1);
            slider.Enable = matlab.lang.OnOffSwitchState(nnz(session.included)>1);
            frame.Enable = slider.Enable;
            update_arrows();
        end
    end

    function set_power_curves(valid)
        nRadii = numel(session.radii_m);
        second = matlab.lang.OnOffSwitchState(nRadii==2);
        powerAxes(2).Visible = second;
        set(powerLines(:,2),'Visible',second);
        markers(2).Visible = second;
        if nRadii==2
            powerGrid.RowHeight = {'1x','1x'};
            xlabel(powerAxes(1),'');
            powerPanel.Title = '双孔径接收功率 · 单击曲线区域可跳帧';
        else
            powerGrid.RowHeight = {'1x',0};
            powerPanel.Title = '孔径接收功率 · 单击曲线区域可跳帧';
        end
        xlabel(powerAxes(nRadii),'信道时间 (s)');
        t = session.time_s(valid);
        span = t([1,end]);
        lineMarker = 'none';
        if numel(valid)==1
            span = span+[-.5 .5]/session.fps;
            lineMarker = 'o';
        end
        for ai = 1:nRadii
            title(powerAxes(ai),sprintf('半径 %g mm',session.radii_m(ai)*1e3));
            for mi = 1:3
                set(powerLines(mi,ai),'XData',t, ...
                    'YData',1e6*session.power_w(valid,mi,ai),'Marker',lineMarker);
            end
            xlim(powerAxes(ai),span);
        end
        % One camera colour scale across frames permits direct brightness comparison.
        lim = double([min(session.camera_e,[],'all'),max(session.camera_e,[],'all')]);
        if lim(2)>lim(1), clim(sceneAx,lim); end
    end

    function select_view(varargin)
        if ~busy && ~isempty(session), show_frame(); end
    end

    function set_frame(src,~)
        if busy || isempty(session), return; end
        valid = find(session.included);
        [~,idx] = min(abs(src.Value-valid));
        frame.Value = valid(idx);
        show_frame();
    end

    function step(direction)
        if busy || isempty(session), return; end
        valid = find(session.included);
        idx = find(valid==frame.Value,1)+direction;
        frame.Value = valid(min(max(idx,1),numel(valid)));
        show_frame();
    end

    function pick_time(ax,~)
        if busy || isempty(session), return; end
        valid = find(session.included);
        point = ax.CurrentPoint;
        [~,idx] = min(abs(session.time_s(valid)-point(1,1)));
        frame.Value = valid(idx);
        show_frame();
    end

    function update_arrows()
        valid = find(session.included);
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
        xy = 1e3*session.command_xy_m(f,:,m);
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
        sceneNote.Tooltip = sprintf('无噪整窗光心 (%.3f, %.3f) mm，指令位置 (%.3f, %.3f) mm。', ...
            ref(1),ref(2),xy(1),xy(2));
        for ai = 1:numel(session.radii_m), markers(ai).Value = session.time_s(f); end
        sample = session.ook.preview;
        centers = sample.bit_time_us(:);
        delta = centers(2)-centers(1);
        bitEdges = [centers-delta/2;centers(end)+delta/2];
        bits = double(sample.tx_bit(:,f));
        set(bitLine,'XData',bitEdges,'YData',[bits;bits(end)]);
        xlim(bitAx,bitEdges([1 end])); xlim(waveAx,bitEdges([1 end]));
        amps = 1e6*double(sample.decision_a(:,f,m,a));
        wrong = logical(sample.error(:,f,m,a));
        set(rxLine,'XData',sample.sample_time_us,'YData',1e6*double(sample.rx_a(:,f,m,a)));
        set(decision,'XData',centers,'YData',amps);
        threshold.Value = 1e6*session.ook.threshold_a(f,m,a);
        set(bad,'XData',centers(wrong),'YData',amps(wrong));
        frameStats.Text = sprintf('半径 %g mm   ·   %s   ·   本帧指向误差 %.1f µm', ...
            r,methodNames{m},1e3*hypot(ref(1)-xy(1),ref(2)-xy(2)));
        values = cell(3,5);
        for mi = 1:3
            values(mi,:) = {methodNames{mi},sprintf('%.3f',1e6*session.power_w(f,mi,a)), ...
                session.ook.errors(f,mi,a),sprintf('%.4g',session.ook.ber(f,mi,a)), ...
                sprintf('%.4g',session.ook.total_ber(mi,a))};
        end
        stats.Data = values;
        counts.Text = sprintf(['本帧统计 %d 个数据比特，波形片段 %d 比特中判错 %d 个。' ...
            '全段 BER 汇总 %d 个共同有效帧。'], ...
            session.ook.payload_bits,numel(bits),nnz(wrong),nnz(session.included));
    end
end

function position(widget,row,col)
widget.Layout.Row = row;
widget.Layout.Column = col;
end
