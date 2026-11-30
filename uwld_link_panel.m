function setRuns = uwld_link_panel(tab)
% 实时结果和归档共用跟踪与 OOK 控件。
runs = {};
result = [];
options = [];
busy = false;
setRuns = @set_runs;
root = fileparts(mfilename('fullpath'));
C = uwld_ui_theme();
ink = C.text;
color = [0.13 0.37 0.56; 0.17 0.54 0.39; 0.79 0.36 0.17];
names = ["固定孔径","理想居中","延迟一帧"];
methods = ["fixed","ideal","delayed"];
lineStyles = {'-','--','-'};
page = uigridlayout(tab,[5 1],'RowHeight',{49,21,'1x',182,30},'RowSpacing',8, ...
    'Padding',[12 10 12 8],'BackgroundColor',C.panel);
controls = uigridlayout(page,[2 9],'RowHeight',{19,25}, ...
    'ColumnWidth',{80,92,99,92,70,104,83,'1x',122}, ...
    'RowSpacing',3,'ColumnSpacing',8,'Padding',[7 0 7 0],'BackgroundColor',C.panel);
mode = dropdown(1,'子谐波级数');
mode.Tag = 'uwld_link_level';
seed = dropdown(2,'波动种子');
dose = dropdown(3,'相机信号档');
dose.Items = {'高','中','低'};
dose.ItemsData = {'high','medium','low'};
dose.Value = 'medium';
defaults = uwld_defaults();
responsivity = number(4,'响应度 (A/W)',defaults.responsivity_a_w,[realmin Inf]);
coupling = number(5,'耦合效率',defaults.coupling,[0 1]);
noise = number(6,'判决噪声 (µA)',defaults.decision_noise_rms_a*1e6,[realmin Inf]);
noise.Tag = 'uwld_link_noise';
noise.Tooltip = '载入案例时采用案例记录的判决噪声。可在此调整后单独计算跟踪与 BER。';
radius = dropdown(7,'显示半径');
radius.Tag = 'uwld_link_radius';
radius.ValueChangedFcn = @(~,~) draw_curves();
runButton = uibutton(controls,'Text','计算跟踪与 BER','Tag','uwld_link_run', ...
    'BackgroundColor',C.accent,'FontColor',C.white,'FontWeight','bold','ButtonPushedFcn',@calculate);
place(runButton,2,8);
dataButton = uibutton(controls,'Text','打开模拟数据集','ButtonPushedFcn',@open_dataset);
place(dataButton,2,9);
formula = uilabel(page,'Text','等概 OOK · P₀ = 0 · I₁ = 响应度 × 耦合效率 × 孔径功率 · BER = Q(I₁/2σ)', ...
    'FontColor',C.mute,'Tooltip', ...
    '假定本帧信道增益已知，取中点判决阈值。σ 是判决电流噪声标准差。');
formula.Layout.Row = 2;
plots = uigridlayout(page,[1 2],'Padding',[9 4 8 4],'ColumnSpacing',14,'BackgroundColor',C.white);
plots.Layout.Row = 3;
powerAxes = uiaxes(plots,'Tag','uwld_link_power');
berAxes = uiaxes(plots,'Tag','uwld_link_ber');
summary = uitable(page,'ColumnName',{'半径 (mm)','方式','有效帧', ...
    '均值 (µW)','标准差 (µW)','闪烁指数','指向 RMS (µm)','平均 BER'}, ...
    'ColumnWidth',{83,110,74,'auto','auto','auto','auto','auto'},'RowName',{},'Tag','uwld_link_table');
summary.Layout.Row = 4;
summary.BackgroundColor = [C.white; C.panel];
footer = uigridlayout(page,[1 2],'Padding',[0 0 0 0],'ColumnWidth',{'1x',122},'BackgroundColor',C.panel);
footer.Layout.Row = 5;
status = uilabel(footer,'Tag','uwld_link_status','FontColor',ink);
exportButton = uibutton(footer,'Text','导出分析','Enable','off','ButtonPushedFcn',@export_analysis);
mode.ValueChangedFcn = @(~,~) set_seeds();
set(findall(page,'-property','FontName'),'FontName',C.font);
set([powerAxes berAxes],'Color',C.white,'XColor',C.mute,'YColor',C.mute, ...
    'GridColor',C.mute,'GridAlpha',0.18);
set_runs({});

    function w = dropdown(col,label)
        place(uilabel(controls,'Text',label,'FontColor',ink),1,col);
        w = uidropdown(controls,'Items',{},'ValueChangedFcn',@invalidate);
        place(w,2,col);
    end

    function w = number(col,label,value,bounds)
        place(uilabel(controls,'Text',label,'FontColor',ink),1,col);
        w = uieditfield(controls,'numeric','Value',value,'Limits',bounds,'ValueChangedFcn',@invalidate);
        place(w,2,col);
    end

    function set_runs(data)
        if ~iscell(data), data = {data}; end
        runs = data(:).';
        if isempty(runs)
            mode.Items = {};
            seed.Items = {};
            radius.Items = {};
            mode.Enable = 'off';
            seed.Enable = 'off';
            radius.Enable = 'off';
            invalidate();
            return
        end
        mode.ItemsData = [];
        mode.Items = cellfun(@(r) sprintf('%d 级',r.parameters.subharmonic_levels), ...
            runs,'UniformOutput',false);
        mode.ItemsData = 1:numel(runs);
        mode.Value = 1;
        mode.Enable = 'on';
        set_seeds();
    end

    function set_seeds()
        r = runs{mode.Value};
        detector = uwld_receiver_settings(r.parameters);
        responsivity.Value = detector.responsivity_a_w;
        coupling.Value = detector.coupling;
        noise.Value = detector.decision_noise_rms_a*1e6;
        noise.Enable = matlab.lang.OnOffSwitchState(strcmp(detector.noise_model,'equivalent'));
        seed.ItemsData = [];
        seed.Items = cellstr(string(r.wave_seeds));
        seed.ItemsData = 1:numel(r.wave_seeds);
        seed.Value = 1;
        seed.Enable = 'on';
        radius.ItemsData = [];
        radius.Items = cellstr(compose('%g mm',r.aperture_radii_m*1e3));
        radius.ItemsData = r.aperture_radii_m;
        radius.Value = r.aperture_radii_m(1);
        radius.Enable = 'on';
        invalidate();
    end

    function invalidate(varargin)
        result = [];
        summary.Data = cell(0,8);
        exportButton.Enable = 'off';
        runButton.Enable = 'off';
        draw_curves();
        if isempty(runs)
            set_status('先运行动态仿真，或使用窗口底部的「载入结果」。');
        elseif numel(runs{mode.Value}.time_s)<2
            set_status('延迟跟踪至少需要两帧。请选择动态结果。');
        else
            set_status('三种方法从第二帧开始配对。已知两电平中点，采用案例接收机设置。');
            runButton.Enable = 'on';
        end
    end

    function calculate(~,~)
        if isempty(runs) || busy, return; end
        busy = true;
        runButton.Enable = 'off';
        set_status('正在积分双孔径功率并计算 OOK BER…');
        drawnow limitrate nocallbacks;
        release = onCleanup(@finish); %#ok<NASGU>
        try
            r = runs{mode.Value};
            settings = struct('responsivity_a_w',responsivity.Value,'coupling',coupling.Value, ...
                'sigma_a',noise.Value*1e-6,'receiver',r.parameters);
            track = uwld_tracking(r,seed.Value,dose.Value);
            ook = uwld_ook(track.rows,r.parameters.input_w,settings);
            joined = innerjoin(track.summary,ook.summary,'Keys',{'level','seed','radius_m','method'});
            [~,order] = ismember(joined.method,methods);
            joined.method_order = order;
            joined = sortrows(joined,{'radius_m','method_order'});
            options = struct('model',r.parameters,'seed',r.wave_seeds(seed.Value), ...
                'camera_signal',dose.Value,'detector',ook.options,'baseline',ook.baseline, ...
                'matlab_release',version,'channel_model',ook.assumptions, ...
                'aperture_integration',track.power_model);
            if isfield(r,'imported_python')
                options.source_archive = r.imported_python;
            end
            result = struct('rows',ook.rows,'summary',removevars(joined,'method_order'));
            d = cell(height(joined),8);
            for j = 1:height(joined)
                d(j,:) = {sprintf('%g',joined.radius_m(j)*1e3),char(names(joined.method_order(j))),joined.n_frames(j), ...
                    joined.mean_power_w(j)*1e6,joined.sd_power_w(j)*1e6, ...
                    sprintf('%.4g',joined.scintillation(j)),joined.pointing_rms_m(j)*1e6, ...
                    sprintf('%.4g',joined.mean_ber(j))};
            end
            summary.Data = d;
            draw_curves();
            if any(joined.n_frames>0)
                exportButton.Enable = 'on';
            end
            framesText = string(max(joined.n_frames));
            if min(joined.n_frames)~=max(joined.n_frames)
                framesText = sprintf('%d–%d',min(joined.n_frames),max(joined.n_frames));
            end
            set_status(sprintf('%d 级 · 种子 %d · 1 电平 %.3g mW · 平均发射 %.3g mW · 每组 %s 帧 · %s', ...
                r.parameters.subharmonic_levels,r.wave_seeds(seed.Value),ook.tx_on_w*1e3, ...
                ook.options.tx_avg_w*1e3,framesText,ook.options.receiver.noise_label));
        catch err
            result = [];
            summary.Data = cell(0,8);
            exportButton.Enable = 'off';
            draw_curves();
            set_status("计算失败。"+string(err.message));
        end
    end

    function finish()
        busy = false;
        if isvalid(runButton)
            runButton.Enable = 'on';
        end
    end

    function draw_curves()
        cla(powerAxes);
        cla(berAxes);
        xlabel(powerAxes,'时间 (s)'); ylabel(powerAxes,'接收功率 (µW)');
        xlabel(berAxes,'时间 (s)'); ylabel(berAxes,'条件 BER');
        title(powerAxes,'孔径功率'); title(berAxes,'OOK 误码率');
        berAxes.YScale = 'log';
        grid(powerAxes,'on'); grid(berAxes,'on');
        berAxes.YMinorGrid = 'off';
        if isempty(result), return; end
        rows = result.rows(result.rows.radius_m==radius.Value & result.rows.included,:);
        title(powerAxes,sprintf('%g mm 孔径功率',radius.Value*1e3));
        title(berAxes,sprintf('%g mm OOK 误码率',radius.Value*1e3));
        hold(powerAxes,'on'); hold(berAxes,'on');
        for m = 1:numel(methods)
            data = sortrows(rows(rows.method==methods(m),:),'time_s');
            if isempty(data), continue; end
            plot(powerAxes,data.time_s,1e6*data.power_w,'Color',color(m,:), ...
                'LineWidth',1.55,'LineStyle',lineStyles{m},'DisplayName',names(m));
            pe = data.conditional_ber;
            pe(pe<=0) = NaN;
            plot(berAxes,data.time_s,pe,'Color',color(m,:), ...
                'LineWidth',1.55,'LineStyle',lineStyles{m},'DisplayName',names(m));
        end
        hold(powerAxes,'off'); hold(berAxes,'off');
        if ~isempty(rows)
            legend(powerAxes,'Location','best');
        end
    end

    function open_dataset(~,~)
        folder = fullfile(root,'数据集','UWLD-Sim-v0.1');
        if isfolder(folder)
            winopen(folder);
        else
            set_status('模拟数据集目录尚未生成，请查看工程下的「数据集」。');
        end
    end

    function export_analysis(~,~)
        if isempty(result), return; end
        folder = uigetdir(fullfile(root,'结果'),'选择跟踪和 BER 分析的保存位置');
        if isequal(folder,0), return; end
        stamp = string(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
        folder = fullfile(folder,"跟踪与误码率_"+stamp);
        try
            assert(~isfolder(folder),'导出目录已存在，请重新保存。');
            [ok,message] = mkdir(folder);
            assert(ok,'%s',message);
            writetable(result.rows,fullfile(folder,'逐帧跟踪与BER.csv'),'Encoding','UTF-8');
            writetable(result.summary,fullfile(folder,'双孔径指标.csv'),'Encoding','UTF-8');
            file = fopen(fullfile(folder,'分析参数.json'),'w','n','UTF-8');
            assert(file>=0,'无法写入分析参数。');
            cleanup = onCleanup(@() fclose(file)); %#ok<NASGU>
            fprintf(file,'%s\n',jsonencode(options,'PrettyPrint',true));
            set_status("已导出到 "+folder);
        catch err
            set_status("导出失败。"+string(err.message));
        end
    end

    function set_status(message)
        status.Text = message;
        status.Tooltip = message;
    end
end

function place(component,row,column)
component.Layout.Row = row;
component.Layout.Column = column;
end

