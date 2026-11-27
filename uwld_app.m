function window = uwld_app(visibility)
% Chinese MATLAB front end for the UWLD model.
if nargin == 0, visibility = 'on'; end
defaults = uwld_defaults;
current = {};
loaded_folder = "";
active = false;
cancelled = false;
progress_tick = [];
spot_key = {};
trend_key = [];
camera_key = {};
trajectory_key = [];
spot_artist = [];
camera_artist = [];
truth_artist = [];
estimate_artist = [];
power_marker = [];
trajectory_artist = [];
trajectory_marker = [];
receiver_view = [];
fields = struct;
ink = [0.12 0.23 0.30];
window = uifigure('Name','UWLD 水下激光通信仿真 · MATLAB', ...
    'Position',[90 70 1210 760],'Color',[.95 .97 .98],'Visible',visibility);
window.CloseRequestFcn = @close_app;
root = uigridlayout(window,[3 1],'RowHeight',{50,'1x',44},'Padding',[14 12 14 10]);
head = uigridlayout(root,[1 2],'ColumnWidth',{'1x',112},'Padding',[0 0 0 0]);
uilabel(head,'Text','UWLD  水下激光通信仿真','FontWeight','bold','FontSize',26,'FontColor',ink);
uibutton(head,'Text','恢复初始参数','ButtonPushedFcn',@reset_config);
tabs = uitabgroup(root);
src = uitab(tabs,'Title','发射端');
chan = uitab(tabs,'Title','信道');
rx = uitab(tabs,'Title','接收端与采样');
out = uitab(tabs,'Title','仿真结果','Tag','uwld_results_tab');
link_tab = uitab(tabs,'Title','跟踪与误码统计','Tag','uwld_link_tab');
set_link_runs = uwld_link_panel(link_tab);
g = sheet(src);
g1 = form(g,'高斯光束',3);
number(g1,1,'真空波长 (nm)','wavelength_m',1e-9);
number(g1,2,'发射功率 (mW)','input_w',1e-3);
number(g1,3,'束腰半径 (mm)','waist_m',1e-3);
note(g1,4,'瑞利距离 z_R = π n w₀² / λ₀');
g2 = form(g,'计算模式',2);
choice(g2,1,'计算模式','mode',{'物理仿真','解析预览'},{'physics','preview'});
number(g2,2,'传播距离 (m)','distance_m',1);
note(g2,3,'解析预览计算理想高斯束和弹道消光。');
g = sheet(chan);
g1 = form(g,'吸收与颗粒散射',8);
number(g1,1,'水体折射率','water_index',1);
number(g1,2,'吸收系数 a (m⁻¹)','absorption',1);
number(g1,3,'散射系数 b (m⁻¹)','scattering',1);
check(g1,4,'Mie 颗粒输运','mie');
number(g1,5,'颗粒直径 (µm)','diameter_m',1e-6);
number(g1,6,'颗粒折射率实部','particle_n',1);
number(g1,7,'颗粒折射率虚部幅值','particle_k',1);
note(g1,8,'弹道分量乘 exp[−(a+b)L]，散射按实际光程计吸收。');
g2 = form(g,'动态湍流与低频补偿',11);
check(g2,1,'动态湍流','turbulence');
choice(g2,2,'湍流谱型','turbulence_spectrum', ...
    {'Nikishov 型海洋谱','柯尔莫哥洛夫谱','修正冯·卡门谱'}, ...
    {'nikishov','kolmogorov','von_karman'});
choice(g2,3,'低频子谐波','subharmonic_levels',{'0 级','3 级','6 级'},[0 3 6]);
choice(g2,4,'相位屏层数','layers',{'20','40','80','160'},[20 40 80 160]);
number(g2,5,'温度耗散率 χₜ (K²/s)','chi_t',1);
number(g2,6,'动能耗散率 ε (m²/s³)','epsilon',1);
number(g2,7,'运动黏度 ν (m²/s)','nu',1);
number(g2,8,'温盐参数 ω','omega',1);
choice(g2,9,'冻结流速度','velocity_mode',{'分层剖面','均匀速度'},{'profile','uniform'});
number(g2,10,'均匀速度 x (mm/s)','vx_m_s',1e-3);
number(g2,11,'均匀速度 y (mm/s)','vy_m_s',1e-3);
note(g2,12,'3 或 6 级子谐波使用 160 层。');
g = sheet(rx);
g1 = form(g,'接收孔径与空间采样',8);
number(g1,1,'主接收孔径半径 (mm)','main_radius_m',1e-3);
check(g1,2,'启用对照孔径','dual');
number(g1,3,'对照孔径半径 (mm)','comparison_radius_m',1e-3);
number(g1,4,'接收视场半角 (°)','fov_deg',1);
number(g1,5,'计算窗口宽度 (mm)','window_m',1e-3);
number(g1,6,'波动网格边长 (像素)','grid',1);
choice(g1,7,'光斑显示网格','display',{'半网格，保守重分箱','原生网格'},{'half','native'});
note(g1,8,'视场角应用于射线散射分量。波动分量使用有限圆孔积分。');
g2 = form(g,'时序与蒙特卡洛预算',10);
number(g2,1,'动态序列帧数','frames',1);
number(g2,2,'帧率 (帧/s)','fps',1);
number(g2,3,'波动起始种子','wave_seed',1);
number(g2,4,'波动种子数','wave_count',1);
number(g2,5,'散射起始种子','mc_seed',1);
number(g2,6,'散射种子数','mc_count',1);
number(g2,7,'每种子父光子包数','packets',1);
check(g2,8,'二维图启用混合 NEE','nee');
number(g2,9,'每次碰撞的提议方向数','directions',1);
note(g2,10,'NEE 用于散射光晕。关闭它后，圆孔功率仍由普通 MC 计算。');

result_area = uigridlayout(out,[1 1],'Padding',[6 4 6 4]);
result_views = uitabgroup(result_area,'Tag','uwld_result_views');
overview = uitab(result_views,'Title','光斑与接收功率','Tag','uwld_result_overview');
receiver = uitab(result_views,'Title','接收端联合回放','Tag','uwld_result_receiver');
results = uigridlayout(overview,[6 2],'RowHeight',{34,28,'1.12x',22,'1x',68}, ...
    'ColumnWidth',{'1x','1x'},'Padding',[10 5 10 8],'RowSpacing',5,'ColumnSpacing',12);
result_controls = uigridlayout(results,[1 8], ...
    'ColumnWidth',{'1x',44,70,59,95,44,76,76},'Padding',[0 2 0 2]);
result_controls.Layout.Column = [1 2];
result_source = uilabel(result_controls,'Text','运行仿真或载入结果后可查看', ...
    'FontColor',ink,'FontWeight','bold','Tag','uwld_result_source');
uilabel(result_controls,'Text','子谐波');
mode_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_level','ValueChangedFcn',@change_result);
uilabel(result_controls,'Text','波动种子');
seed_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_seed','ValueChangedFcn',@change_frame);
uilabel(result_controls,'Text','第几帧');
frame_result = uispinner(result_controls,'Limits',[1 Inf],'RoundFractionalValues','on', ...
    'Enable','off','Tag','uwld_result_frame','ValueChangedFcn',@select_frame);
playing = false;
play_button = uibutton(result_controls,'Text','播放','Enable','off', ...
    'Tag','uwld_result_play','ButtonPushedFcn',@play_frames);

sel = uigridlayout(results,[1 4],'ColumnWidth',{120,100,112,'1x'},'Padding',[0 0 0 0]);
component = uidropdown(sel,'Items',{'联合光斑','动态弹道','散射均值','散射标准误'}, ...
    'ValueChangedFcn',@change_frame,'Tag','uwld_component');
scale = uidropdown(sel,'Items',{'线性色标','对数色标'},'ValueChangedFcn',@change_frame);
uibutton(sel,'Text','保存光斑图','ButtonPushedFcn',@save_image);
opts = uigridlayout(results,[1 5],'ColumnWidth',{65,78,90,104,'1x'},'Padding',[0 0 0 0]);
uilabel(opts,'Text','相机曝光');
dose = uidropdown(opts,'Items',{'高','中','低'},'ItemsData',{'high','medium','low'},'Enable','off', ...
    'Value','medium','Tag','uwld_camera_dose','ValueChangedFcn',@change_frame);
camera_noise = uicheckbox(opts,'Text','相机噪声','Value',true,'Enable','off', ...
    'Tag','uwld_camera_noise','ValueChangedFcn',@change_frame);
refresh_button = uibutton(opts,'Text','刷新定位','Enable','off','ButtonPushedFcn',@refresh_camera);
image_ax = uiaxes(results,'Tag','uwld_spot_axes');
camera_ax = uiaxes(results,'Tag','uwld_camera_axes');
frame_readout = uilabel(results,'Tag','uwld_result_time','FontColor',ink);
location_view = uilabel(results,'Tag','uwld_camera_readout','FontColor',ink);
power_ax = uiaxes(results,'Tag','uwld_power_axes');
center_ax = uiaxes(results,'Tag','uwld_center_axes');
title(image_ax,'仿真光强 (W/m²)');
title(camera_ax,'相机观测 (电子数)');
title(power_ax,'孔径接收功率');
title(center_ax,'物理质心轨迹');
summary_view = uitextarea(results,'Editable','off','FontSize',12);
summary_view.Layout.Column = [1 2];

bar = uigridlayout(root,[1 8],'ColumnWidth',{105,115,64,110,106,106,100,'1x'},'Padding',[0 0 0 0]);
start = uibutton(bar,'Text','运行仿真','FontWeight','bold','BackgroundColor',[.09 .43 .47], ...
    'FontColor','white','Tag','uwld_start','ButtonPushedFcn',@(~,~) simulate(false));
compare = uibutton(bar,'Text','对照 0 / 3 / 6 级','ButtonPushedFcn',@(~,~) simulate(true));
stop = uibutton(bar,'Text','停止','Enable','off','ButtonPushedFcn',@request_stop);
save_button = uibutton(bar,'Text','导出结果','Enable','off','ButtonPushedFcn',@save_result);
import_button = uibutton(bar,'Text','载入结果','ButtonPushedFcn',@load_result);
uibutton(bar,'Text','保存参数','ButtonPushedFcn',@save_config);
force = uicheckbox(bar,'Text','强制重新算','Tag','uwld_force', ...
    'Tooltip','勾选后重新计算波动场与散射分量。');
status = uilabel(bar,'Text','就绪','FontColor',ink,'Tooltip','就绪','Tag','uwld_status');

    function layout = sheet(parent)
        layout = uigridlayout(parent,[2 2],'RowHeight',{'fit','1x'}, ...
            'ColumnWidth',{'1x','1x'},'Padding',[16 12 16 12],'Scrollable','on');
    end

    function inner = form(parent,title,rows)
        panel = uipanel(parent,'Title',title,'FontWeight','bold','FontSize',15);
        inner = uigridlayout(panel,[rows+1,2],'ColumnWidth',{'1x','1x'}, ...
            'RowHeight',[repmat({29},1,rows+1)],'Padding',[12 8 12 8]);
    end

    function w = label_at(parent,row,title)
        w = uilabel(parent,'Text',title,'FontColor',ink);
        w.Layout.Row = row;
        w.Layout.Column = 1;
    end

    function note(parent,row,title)
        w = uilabel(parent,'Text',title,'FontColor',[.27 .36 .4],'WordWrap','on');
        w.Layout.Row = row;
        w.Layout.Column = [1 2];
    end

    function number(parent,row,title,key,scale)
        label_at(parent,row,title);
        % Numeric fields retain full precision even when display is rounded.
        w = uieditfield(parent,'numeric','Value',defaults.(key)/scale,'ValueDisplayFormat','%.9g');
        w.Layout.Row = row;
        w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',scale,'numeric',true);
    end

    function choice(parent,row,title,key,items,values)
        label_at(parent,row,title);
        w = uidropdown(parent,'Items',items,'ItemsData',values,'Value',defaults.(key));
        w.Layout.Row = row;
        w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
    end

    function check(parent,row,title,key)
        label_at(parent,row,title);
        w = uicheckbox(parent,'Value',defaults.(key),'Text','启用');
        w.Layout.Row = row;
        w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
    end

    function p = collect()
        p = defaults;
        keys = fieldnames(fields);
        for i = 1:numel(keys)
            info = fields.(keys{i});
            value = info.widget.Value;
            if info.numeric, value = value*info.scale; end
            p.(keys{i}) = value;
        end
    end

    function fill(p)
        keys = fieldnames(fields);
        for i = 1:numel(keys)
            key = keys{i};
            if ~isfield(p,key), continue; end
            info = fields.(key);
            value = p.(key);
            if info.numeric, value = value/info.scale; end
            info.widget.Value = value;
        end
    end

    function reset_config(~,~)
        fill(defaults);
        set_status('已恢复初始参数。初始预算用于快速试跑。');
    end

    function save_config(~,~)
        [name,folder] = uiputfile('*.json','保存仿真参数','config.json');
        if isequal(name,0), return; end
        try
            write_json(fullfile(folder,name),struct('schema',1,'parameters_si',collect()));
            set_status('已保存参数');
        catch err
            show_error(err);
        end
    end

    function simulate(is_comparison)
        if active, return; end
        p = collect();
        levels = p.subharmonic_levels;
        if is_comparison, levels = [0 3 6]; end
        playing = false;
        active = true;
        cancelled = false;
        progress_tick = [];
        inputs_enabled('off');
        stop.Enable = 'on';
        set_status('正在计算');
        drawnow
        try
            completed = uwld_run(p,@progress,levels,force.Value);
            use_result(completed,"");
            set_status('仿真已完成');
        catch err
            if strcmp(err.identifier,'UWLD:Cancelled')
                set_status('本次运行已停止');
            else
                show_error(err);
            end
        end
        active = false;
        stop.Enable = 'off';
        inputs_enabled('on');
    end

    function inputs_enabled(state)
        start.Enable = state; compare.Enable = state; import_button.Enable = state;
        force.Enable = state;
        if ~isempty(current), save_button.Enable = state; end
    end

    function progress(f,m)
        if cancelled, error('UWLD:Cancelled','本次运行已停止。'); end
        if isempty(progress_tick) || toc(progress_tick)>=0.10 || f==1
            set_status(sprintf('%.0f%% · %s',100*f,m));
            drawnow limitrate
            progress_tick = tic;
        end
        if cancelled, error('UWLD:Cancelled','本次运行已停止。'); end
    end

    function close_app(~,~)
        if active
            request_stop();
        else
            playing = false;
            delete(window);
        end
    end

    function select_result_view(varargin)
        if tabs.SelectedTab ~= out
            playing = false;
            return
        end
        selected = result_views.SelectedTab;
        if selected == receiver
            playing = false;
            if isempty(receiver_view)
                receiver_view = uwld_receiver_replay(receiver);
            end
            return
        end
        change_frame();
    end

    function request_stop(varargin)
        cancelled = true;
        set_status('正在停止计算');
    end

    function set_status(message)
        status.Text = message;
        status.Tooltip = message;
    end

    function show_error(err)
        set_status(err.message);
        if strcmp(window.Visible,'on')
            uialert(window,err.message,'运行提示');
        else
            warning('UWLD:App', '%s', getReport(err,'extended','hyperlinks','off'));
        end
    end

    function use_result(data,folder)
        if ~iscell(data), data = {data}; end
        current = data;
        loaded_folder = string(folder);
        set_link_runs(current);
        playing = false;
        spot_key = {};
        trend_key = [];
        camera_key = {};
        trajectory_key = [];
        mode_result.Items = cellfun(@(r) sprintf('%d 级',r.parameters.subharmonic_levels), ...
            current,'UniformOutput',false);
        mode_result.ItemsData = 1:numel(current);
        mode_result.Value = 1;
        mode_result.Enable = 'on';
        seed_result.Enable = 'on';
        frame_result.Enable = 'on';
        dose.Enable = 'on';
        camera_noise.Enable = 'on';
        refresh_button.Enable = 'on';
        result_views.SelectedTab = overview;
        tabs.SelectedTab = out;
        change_result();
        select_result_view();
        save_button.Enable = 'on';
    end

    function change_result(varargin)
        playing = false;
        r = current{mode_result.Value};
        seed_result.Items = cellstr(string(r.wave_seeds));
        seed_result.ItemsData = 1:numel(r.wave_seeds);
        seed_result.Value = 1;
        frame_result.Value = 1;
        frame_result.Limits = [1 max(2,numel(r.time_s))];
        play_button.Enable = matlab.lang.OnOffSwitchState(numel(r.time_s)>1);
        physics = sprintf('%.6g m · %.6g nm',r.parameters.distance_m,1e9*r.parameters.wavelength_m);
        if strlength(loaded_folder)==0
            result_source.Text = ['本次运行 · ' physics];
            result_source.Tooltip = result_source.Text;
        else
            [~,folder_name,folder_ext] = fileparts(loaded_folder);
            folder_name = folder_name+folder_ext;
            if strlength(folder_name)>36
                folder_name = extractBefore(folder_name,36)+"…";
            end
            result_source.Text = "已载入 · "+physics+" · "+folder_name;
            result_source.Tooltip = "已载入 · "+physics+newline+loaded_folder;
        end
        change_frame();
    end

    function change_frame(varargin)
        if isempty(current) || tabs.SelectedTab ~= out || result_views.SelectedTab == receiver, return; end
        idx = mode_result.Value;
        r = current{idx};
        sidx = seed_result.Value;
        j = min(numel(r.time_s),frame_result.Value);
        if frame_result.Value~=j, frame_result.Value = j; end
        update_spot(r,idx,sidx,j)
        update_trend(r,idx,sidx)
        power_marker.Value = r.time_s(j);
        update_camera(r,idx,sidx,j)
        frame_readout.Text = sprintf('第 %d / %d 帧 · t = %.4g s',j,numel(r.time_s),r.time_s(j));
    end

    function select_frame(varargin)
        playing = false;
        change_frame();
    end

    function update_spot(r,idx,sidx,j)
        component_name = component.Value;
        keyed_frame = j;
        if startsWith(component_name,'散射'), keyed_frame = 0; end
        next = {idx,sidx,keyed_frame,component_name,scale.Value};
        if isequal(spot_key,next), return; end
        switch component_name
            case '动态弹道'
                [im,x] = plot_grid(r.waves{sidx}.ballistic_map_w(:,:,j),r.x_m,r.parameters.display);
            case '散射均值'
                [im,x] = plot_grid(r.scattering.map_w,r.x_m,r.parameters.display);
            case '散射标准误'
                x = r.x_m;
                if strcmp(r.parameters.display,'half')
                    im = r.scattering.map_half_se_w;
                    x = half_axis(x);
                else
                    im = r.scattering.map_se_w;
                end
            otherwise
                map = r.waves{sidx}.ballistic_map_w(:,:,j)+r.scattering.map_w;
                [im,x] = plot_grid(map,r.x_m,r.parameters.display);
        end
        dx = abs(x(2)-x(1));
        spot_artist = update_image(image_ax,spot_artist,x,im/dx^2,component_name+" (W/m²)");
        update_scale(image_ax,im/dx^2,strcmp(scale.Value,'对数色标'));
        spot_key = next;
    end

    function update_trend(r,idx,sidx)
        next = [idx,sidx];
        if isequal(trend_key,next), return; end
        m = r.waves{sidx}.metrics;
        if isgraphics(power_marker), delete(power_marker); end
        cla(power_ax)
        hold(power_ax,'on')
        names = strings(1,numel(r.aperture_radii_m));
        for i = 1:numel(names)
            names(i) = sprintf('半径 %.3g mm',r.aperture_radii_m(i)*1e3);
            plot(power_ax,r.time_s,1e6*m.("aperture"+i+"_joint_w"),'-o', ...
                'MarkerSize',3,'DisplayName',names(i));
        end
        hold(power_ax,'off')
        power_marker = xline(power_ax,r.time_s(1),'--','Color',[.18 .24 .30], ...
            'HandleVisibility','off','Tag','uwld_power_frame');
        xlabel(power_ax,'时间 (s)'); ylabel(power_ax,'接收功率 (µW)');
        title(power_ax,'孔径接收功率'); grid(power_ax,'on'); legend(power_ax,'Location','best');
        st = r.series{sidx};
        lines = compose('%s，平均 %.4g µW，标准差 %.4g µW，闪烁指数 %.4g', ...
            names(:),st.mean_w(:)*1e6,st.sd_w(:)*1e6,st.scintillation(:));
        center_line = string(sprintf('种子 %d，质心漂移 RMS %.4g µm，二阶矩半径 x/y %.4g / %.4g mm', ...
            st.seed,st.centroid_rms_m*1e6,st.mean_width_m*1e3));
        if strcmp(r.parameters.display,'half')
            relative = r.scattering.relative_half_l2_se;
        else
            relative = r.scattering.relative_l2_se;
        end
        if strcmp(r.parameters.mode,'preview')
            precision = "解析预览 · 理想高斯束和弹道消光";
        elseif ~(r.parameters.mie && r.parameters.scattering>0)
            precision = "散射分量关闭";
        elseif isfinite(relative)
            precision = string(sprintf('当前网格散射均值图 L2 相对标准误 %.3g%%（参考线 10%%）',100*relative));
        else
            precision = "散射图的不确定性无法从本次样本估计";
        end
        summary = [center_line; strjoin(lines,"    |    "); precision];
        if isfield(r,'execution')
            timing = r.execution;
            summary(end+1) = sprintf('用时 %.2f 秒 · 波动场缓存命中 %d/%d · 散射缓存 %s', ...
                timing.elapsed_s,nnz(timing.wave_cache_hits),numel(timing.wave_cache_hits), ...
                cache_message(timing.scatter_cache_hit,r.parameters));
        end
        summary_view.Value = summary;
        trend_key = next;
    end

    function refresh_camera(varargin)
        camera_key = {};
        change_frame();
    end

    function update_camera(r,idx,sidx,j)
        next = {idx,sidx,j,dose.Value,camera_noise.Value};
        if isequal(camera_key,next), return; end
        data = r.waves{sidx}.ballistic_map_w(:,:,j)+r.scattering.map_w;
        [camera_data,camera_x] = plot_grid(data,r.x_m,r.parameters.display);
        camera = uwld_localize(camera_data,camera_x,struct('dose',dose.Value,'seed',r.wave_seeds(sidx), ...
            'level',r.parameters.subharmonic_levels,'noise_enabled',camera_noise.Value),j);
        camera_artist = update_image(camera_ax,camera_artist,camera_x,camera.image_e,'相机观测 (电子数)');
        if isempty(truth_artist) || ~isgraphics(truth_artist)
            truth_artist = line(camera_ax,NaN,NaN,'Color','w','Marker','+', ...
                'LineStyle','none','MarkerSize',12,'LineWidth',1.6,'DisplayName','物理光斑质心');
            estimate_artist = line(camera_ax,NaN,NaN,'Color','c','Marker','x', ...
                'LineStyle','none','MarkerSize',9,'LineWidth',1.5,'DisplayName','相机估计质心');
        end
        set(truth_artist,'XData',1000*camera.truth_m(1),'YData',1000*camera.truth_m(2));
        set(estimate_artist,'XData',1000*camera.estimates_m(:,1),'YData',1000*camera.estimates_m(:,2));
        m = r.waves{sidx}.metrics;
        if isempty(trajectory_artist) || ~isgraphics(trajectory_artist)
            trajectory_artist = line(center_ax,NaN,NaN,'Color',[.1 .47 .54]);
            trajectory_marker = line(center_ax,NaN,NaN,'Marker','o','LineStyle','none', ...
                'Color',[.79 .27 .16],'LineWidth',1.4,'Tag','uwld_center_frame');
            axis(center_ax,'equal'); grid(center_ax,'on'); xlabel(center_ax,'x (mm)'); ylabel(center_ax,'y (mm)');
            title(center_ax,'物理质心轨迹');
        end
        if ~isequal(trajectory_key,[idx,sidx])
            set(trajectory_artist,'XData',1000*m.center_x_m,'YData',1000*m.center_y_m);
            trajectory_key = [idx,sidx];
        end
        set(trajectory_marker,'XData',1000*m.center_x_m(j),'YData',1000*m.center_y_m(j));
        location_view.Text = sprintf('＋ 参考 · × 估计   |   全窗误差 %.3g px · 连通域误差 %.3g px',camera.error_px);
        location_view.Tooltip = sprintf('参考质心 x/y = %.5g / %.5g mm。相机观测使用模拟曝光、背景和噪声设置。', ...
            1000*camera.truth_m);
        camera_key = next;
    end

    function play_frames(varargin)
        if isempty(current), return; end
        if playing, playing = false; return; end
        playing = true;
        play_button.Text = '暂停';
        r = current{mode_result.Value};
        first = frame_result.Value;
        if first==numel(r.time_s), first = 1; end
        for j = first:numel(r.time_s)
            if ~isvalid(window) || ~playing || tabs.SelectedTab ~= out || result_views.SelectedTab ~= overview
                break
            end
            lap = tic;
            frame_result.Value = j;
            change_frame();
            pause(max(.001,max(.04,1/r.parameters.fps)-toc(lap)))
        end
        playing = false;
        if isvalid(window), play_button.Text = '播放'; end
    end

    function save_result(~,~)
        parent = uigetdir(fullfile(fileparts(mfilename('fullpath'))),'选择结果输出目录');
        if isequal(parent,0), return; end
        try
            dest = uwld_export(current,parent);
            set_status("结果已保存到 "+dest);
        catch err
            show_error(err);
        end
    end

    function save_image(~,~)
        if isempty(current), return; end
        [name,folder] = uiputfile('*.png','保存当前光斑图','光斑.png');
        if isequal(name,0), return; end
        try
            exportgraphics(image_ax,fullfile(folder,name),'Resolution',180);
            set_status('已保存光斑图');
        catch err
            show_error(err);
        end
    end

    function load_result(~,~)
        folder = uigetdir(fullfile(fileparts(mfilename('fullpath'))),'选择 MATLAB 或 Python 仿真结果目录');
        if isequal(folder,0), return; end
        try
            runs = uwld_load_results(folder);
            use_result(runs,folder);
            set_status('已载入结果');
        catch err
            show_error(err);
        end
    end

tabs.SelectionChangedFcn = @select_result_view;
result_views.SelectionChangedFcn = @select_result_view;
end

function [image,x] = plot_grid(image,x,display)
if strcmp(display,'half')
    image = image(1:2:end,1:2:end)+image(2:2:end,1:2:end) ...
        +image(1:2:end,2:2:end)+image(2:2:end,2:2:end);
    x = half_axis(x);
end
end

function x = half_axis(x)
x = (x(1:2:end)+x(2:2:end))/2;
end

function artist = update_image(ax,artist,x,data,label)
bounds = 1e3*x([1,end]);
if isempty(artist) || ~isgraphics(artist)
    artist = imagesc(ax,bounds,bounds,data);
    ax.YDir = 'normal';
    axis(ax,'image');
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    colormap(ax,'hot'); colorbar(ax);
else
    if ~isequal(artist.XData,bounds) || ~isequal(size(artist.CData),size(data))
        set(artist,'XData',bounds,'YData',bounds,'CData',data);
        axis(ax,'image');
    else
        artist.CData = data;
    end
end
if ~strcmp(ax.Title.String,label), ax.Title.String = label; end
end

function update_scale(ax,data,logarithmic)
if logarithmic
    positive = data(isfinite(data) & data>0);
    if ~isempty(positive)
        upper = max(positive);
        lower = max(min(positive),upper*1e-9);
        ax.CLim = [min(lower,upper/2),upper];
        if ~strcmp(ax.ColorScale,'log'), ax.ColorScale = 'log'; end
        return
    end
end
if ~strcmp(ax.ColorScale,'linear'), ax.ColorScale = 'linear'; end
if ~strcmp(ax.CLimMode,'auto'), ax.CLimMode = 'auto'; end
end

function message = cache_message(hit,p)
if strcmp(p.mode,'preview') || ~p.mie || p.scattering==0
    message = '无需计算';
elseif hit
    message = '命中';
else
    message = '未命中';
end
end

function write_json(path,document)
[f,reason] = fopen(path,'w','n','UTF-8');
assert(f>=0,'%s',reason);
cleanup = onCleanup(@() fclose(f));
fprintf(f,'%s\n',jsonencode(document,'PrettyPrint',true));
end

