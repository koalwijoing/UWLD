function window = uwld_app(visibility)
% UWLD_APP  水下激光通信仿真主界面（改版 2026-11-27）
% 新增：多场景链路预算、BER 降低方案对比、水下湍流统计分析标签页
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

% ── 颜色系统 ───────────────────────────────────────────────
C = struct( ...
    'bg',    [0.11 0.13 0.16], ...   % 深背景
    'panel', [0.15 0.18 0.22], ...   % 面板背景
    'card',  [0.19 0.22 0.27], ...   % 卡片
    'accent',[0.20 0.60 0.80], ...   % 蓝绿强调色
    'green', [0.25 0.73 0.52], ...   % 绿色成功
    'warn',  [0.95 0.70 0.20], ...   % 警告黄
    'err',   [0.90 0.35 0.30], ...   % 红色错误
    'text',  [0.90 0.93 0.96], ...   % 主文字
    'mute',  [0.55 0.62 0.70]);      % 次要文字

window = uifigure('Name','UWLD  水下激光通信仿真', ...
    'Position',[60 40 1360 840], ...
    'Color',C.bg, ...
    'Visible',visibility);
window.CloseRequestFcn = @close_app;

% ── 整体布局 ──────────────────────────────────────────────
root = uigridlayout(window,[3 1], ...
    'RowHeight',{54,'1x',46}, ...
    'Padding',[0 0 0 0],'RowSpacing',0, ...
    'BackgroundColor',C.bg);

% ── 顶栏 ──────────────────────────────────────────────────
head = uigridlayout(root,[1 4], ...
    'ColumnWidth',{36,'1x',140,120}, ...
    'Padding',[12 0 14 0],'ColumnSpacing',10, ...
    'BackgroundColor',[0.09 0.11 0.14]);
head.Layout.Row = 1;

% 图标占位（蓝绿圆点）
icon_label = uilabel(head,'Text','◉', ...
    'FontSize',24,'FontColor',C.accent,'HorizontalAlignment','center');
icon_label.Layout.Column = 1;

title_label = uilabel(head,'Text','UWLD  水下激光通信仿真', ...
    'FontWeight','bold','FontSize',22,'FontColor',C.text);
title_label.Layout.Column = 2;

reset_btn_head = uibutton(head,'Text','恢复默认参数', ...
    'BackgroundColor',C.card,'FontColor',C.mute, ...
    'ButtonPushedFcn',@reset_config);
reset_btn_head.Layout.Column = 3;

status = uilabel(head,'Text','就绪', ...
    'FontColor',C.accent,'HorizontalAlignment','right', ...
    'Tooltip','就绪','Tag','uwld_status');
status.Layout.Column = 4;

% ── 主 TabGroup ───────────────────────────────────────────
tabs = uitabgroup(root,'TabLocation','top');
tabs.Layout.Row = 2;

src       = uitab(tabs,'Title',' 发射端 ');
chan      = uitab(tabs,'Title',' 信道 ');
rx        = uitab(tabs,'Title',' 接收端与采样 ');
out       = uitab(tabs,'Title',' 仿真结果 ','Tag','uwld_results_tab');
link_tab  = uitab(tabs,'Title',' 跟踪与误码 ','Tag','uwld_link_tab');
scan_tab  = uitab(tabs,'Title',' 多场景分析 ');
ber_tab   = uitab(tabs,'Title',' BER 降低方案 ');
turb_tab  = uitab(tabs,'Title',' 湍流统计 ');

set_link_runs = uwld_link_panel(link_tab);

% 给每个 tab 着色
all_tabs = [src chan rx out link_tab scan_tab ber_tab turb_tab];
for t = all_tabs
    try, t.BackgroundColor = C.panel; catch, end
end

% ════════════════════════════════════════════════════════════
%  发射端
% ════════════════════════════════════════════════════════════
g = sheet(src);
g1 = form(g,'高斯光束',3,C);
number(g1,1,'真空波长 (nm)','wavelength_m',1e-9,C);
number(g1,2,'发射功率 (mW)','input_w',1e-3,C);
number(g1,3,'束腰半径 (mm)','waist_m',1e-3,C);
note(g1,4,'瑞利距离 z_R = π n w₀² / λ₀',C);

g2 = form(g,'计算模式',2,C);
choice(g2,1,'计算模式','mode',{'物理仿真','解析预览'},{'physics','preview'},C);
number(g2,2,'传播距离 (m)','distance_m',1,C);
note(g2,3,'解析预览：理想高斯束+弹道消光，不含湍流/散射。',C);

% ════════════════════════════════════════════════════════════
%  信道
% ════════════════════════════════════════════════════════════
g = sheet(chan);
g1 = form(g,'吸收与颗粒散射',8,C);
number(g1,1,'水体折射率','water_index',1,C);
number(g1,2,'吸收系数 a (m⁻¹)','absorption',1,C);
number(g1,3,'散射系数 b (m⁻¹)','scattering',1,C);
check(g1,4,'Mie 颗粒输运','mie',C);
number(g1,5,'颗粒直径 (µm)','diameter_m',1e-6,C);
number(g1,6,'颗粒折射率实部','particle_n',1,C);
number(g1,7,'颗粒折射率虚部幅值','particle_k',1,C);
note(g1,8,'弹道分量乘 exp[−(a+b)L]，散射按实际光程计吸收。',C);

% 水体快速预设按钮行
preset_panel = uipanel(g,'Title','水体预设','FontWeight','bold','FontSize',13, ...
    'BackgroundColor',C.card,'ForegroundColor',C.text,'BorderType','line');
preset_grid = uigridlayout(preset_panel,[1 6],'ColumnWidth',repmat({'1x'},1,6), ...
    'Padding',[8 6 8 6],'BackgroundColor',C.card);
presets = uwld_water_presets();
preset_colors = {C.accent, [0.35 0.75 0.60], C.warn, C.err, [0.45 0.60 0.90], [0.75 0.45 0.80]};
for pi_ = 1:min(6, numel(presets))
    p = presets(pi_);
    btn = uibutton(preset_grid,'Text',p.name, ...
        'BackgroundColor',preset_colors{pi_},'FontColor',[0 0 0], ...
        'FontSize',11,'Tooltip',sprintf('%s\na=%.3f  b=%.3f', p.description, p.absorption, p.scattering));
    btn.ButtonPushedFcn = @(~,~) apply_water_preset(p);
end

g2 = form(g,'动态湍流与低频补偿',11,C);
check(g2,1,'动态湍流','turbulence',C);
choice(g2,2,'湍流谱型','turbulence_spectrum', ...
    {'Nikishov 型海洋谱','Kolmogorov 谱','修正 von Kármán 谱'}, ...
    {'nikishov','kolmogorov','von_karman'},C);
choice(g2,3,'低频子谐波','subharmonic_levels',{'0 级','3 级','6 级'},[0 3 6],C);
choice(g2,4,'相位屏层数','layers',{'20','40','80','160'},[20 40 80 160],C);
number(g2,5,'温度耗散率 χₜ (K²/s)','chi_t',1,C);
number(g2,6,'动能耗散率 ε (m²/s³)','epsilon',1,C);
number(g2,7,'运动黏度 ν (m²/s)','nu',1,C);
number(g2,8,'温盐参数 ω','omega',1,C);
choice(g2,9,'冻结流速度','velocity_mode',{'分层剖面','均匀速度'},{'profile','uniform'},C);
number(g2,10,'均匀速度 x (mm/s)','vx_m_s',1e-3,C);
number(g2,11,'均匀速度 y (mm/s)','vy_m_s',1e-3,C);
note(g2,12,'3 或 6 级子谐波建议使用 160 层。',C);

% ════════════════════════════════════════════════════════════
%  接收端与采样
% ════════════════════════════════════════════════════════════
g = sheet(rx);
g1 = form(g,'接收孔径与空间采样',8,C);
number(g1,1,'主接收孔径半径 (mm)','main_radius_m',1e-3,C);
check(g1,2,'启用对照孔径','dual',C);
number(g1,3,'对照孔径半径 (mm)','comparison_radius_m',1e-3,C);
number(g1,4,'接收视场半角 (°)','fov_deg',1,C);
number(g1,5,'计算窗口宽度 (mm)','window_m',1e-3,C);
number(g1,6,'波动网格边长 (像素)','grid',1,C);
choice(g1,7,'光斑显示网格','display',{'半网格，保守重分箱','原生网格'},{'half','native'},C);
note(g1,8,'视场角应用于射线散射；波动分量使用有限圆孔积分。',C);

g2 = form(g,'时序与蒙特卡洛预算',10,C);
number(g2,1,'动态序列帧数','frames',1,C);
number(g2,2,'帧率 (帧/s)','fps',1,C);
number(g2,3,'波动起始种子','wave_seed',1,C);
number(g2,4,'波动种子数','wave_count',1,C);
number(g2,5,'散射起始种子','mc_seed',1,C);
number(g2,6,'散射种子数','mc_count',1,C);
number(g2,7,'每种子父光子包数','packets',1,C);
check(g2,8,'二维图启用混合 NEE','nee',C);
number(g2,9,'每次碰撞的提议方向数','directions',1,C);
note(g2,10,'NEE 用于散射光晕；关闭后圆孔功率仍由普通 MC 计算。',C);

% ════════════════════════════════════════════════════════════
%  仿真结果（保留原有逻辑，视觉更新）
% ════════════════════════════════════════════════════════════
result_area = uigridlayout(out,[1 1],'Padding',[6 4 6 4], ...
    'BackgroundColor',C.panel);
result_views = uitabgroup(result_area,'Tag','uwld_result_views');
overview = uitab(result_views,'Title','光斑与接收功率','Tag','uwld_result_overview');
receiver = uitab(result_views,'Title','接收端联合回放','Tag','uwld_result_receiver');

results = uigridlayout(overview,[6 2], ...
    'RowHeight',{34,28,'1.12x',22,'1x',68}, ...
    'ColumnWidth',{'1x','1x'},'Padding',[10 5 10 8], ...
    'RowSpacing',5,'ColumnSpacing',12,'BackgroundColor',C.panel);

result_controls = uigridlayout(results,[1 8], ...
    'ColumnWidth',{'1x',44,70,59,95,44,76,76},'Padding',[0 2 0 2], ...
    'BackgroundColor',C.panel);
result_controls.Layout.Column = [1 2];

result_source = uilabel(result_controls,'Text','运行仿真或载入结果后可查看', ...
    'FontColor',C.accent,'FontWeight','bold','Tag','uwld_result_source');
uilabel(result_controls,'Text','子谐波','FontColor',C.mute);
mode_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_level','ValueChangedFcn',@change_result);
uilabel(result_controls,'Text','波动种子','FontColor',C.mute);
seed_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_seed','ValueChangedFcn',@change_frame);
uilabel(result_controls,'Text','第几帧','FontColor',C.mute);
frame_result = uispinner(result_controls,'Limits',[1 Inf],'RoundFractionalValues','on', ...
    'Enable','off','Tag','uwld_result_frame','ValueChangedFcn',@select_frame);
playing = false;
play_button = uibutton(result_controls,'Text','▶ 播放','Enable','off', ...
    'Tag','uwld_result_play','ButtonPushedFcn',@play_frames, ...
    'BackgroundColor',C.card,'FontColor',C.text);

sel = uigridlayout(results,[1 4],'ColumnWidth',{120,100,112,'1x'},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
component = uidropdown(sel,'Items',{'联合光斑','动态弹道','散射均值','散射标准误'}, ...
    'ValueChangedFcn',@change_frame,'Tag','uwld_component');
scale = uidropdown(sel,'Items',{'线性色标','对数色标'},'ValueChangedFcn',@change_frame);
uibutton(sel,'Text','保存光斑图','ButtonPushedFcn',@save_image, ...
    'BackgroundColor',C.card,'FontColor',C.text);

opts = uigridlayout(results,[1 5],'ColumnWidth',{65,78,90,104,'1x'},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
uilabel(opts,'Text','相机曝光','FontColor',C.mute);
dose = uidropdown(opts,'Items',{'高','中','低'},'ItemsData',{'high','medium','low'}, ...
    'Enable','off','Value','medium','Tag','uwld_camera_dose','ValueChangedFcn',@change_frame);
camera_noise = uicheckbox(opts,'Text','相机噪声','Value',true,'Enable','off', ...
    'Tag','uwld_camera_noise','ValueChangedFcn',@change_frame,'FontColor',C.text);
refresh_button = uibutton(opts,'Text','刷新定位','Enable','off','ButtonPushedFcn',@refresh_camera, ...
    'BackgroundColor',C.card,'FontColor',C.text);

image_ax    = uiaxes(results,'Tag','uwld_spot_axes','Color',C.bg,'XColor',C.mute,'YColor',C.mute);
camera_ax   = uiaxes(results,'Tag','uwld_camera_axes','Color',C.bg,'XColor',C.mute,'YColor',C.mute);
frame_readout   = uilabel(results,'Tag','uwld_result_time','FontColor',C.mute);
location_view   = uilabel(results,'Tag','uwld_camera_readout','FontColor',C.mute);
power_ax   = uiaxes(results,'Tag','uwld_power_axes','Color',C.bg,'XColor',C.mute,'YColor',C.mute);
center_ax  = uiaxes(results,'Tag','uwld_center_axes','Color',C.bg,'XColor',C.mute,'YColor',C.mute);
title(image_ax,'仿真光强 (W/m²)','Color',C.text);
title(camera_ax,'相机观测 (电子数)','Color',C.text);
title(power_ax,'孔径接收功率','Color',C.text);
title(center_ax,'物理质心轨迹','Color',C.text);
summary_view = uitextarea(results,'Editable','off','FontSize',12, ...
    'BackgroundColor',C.card,'FontColor',C.text);
summary_view.Layout.Column = [1 2];

% ════════════════════════════════════════════════════════════
%  多场景链路预算标签页
% ════════════════════════════════════════════════════════════
scan_root = uigridlayout(scan_tab,[1 2],'ColumnWidth',{300,'1x'},'Padding',[12 10 12 10], ...
    'BackgroundColor',C.panel,'ColumnSpacing',12);

% 左：参数面板
scan_param_panel = uipanel(scan_root,'Title','扫描参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.card,'ForegroundColor',C.text,'BorderType','line');
scan_params = uigridlayout(scan_param_panel,[14 2],'ColumnWidth',{'1x','1x'}, ...
    'RowHeight',repmat({28},1,14),'Padding',[10 8 10 8],'BackgroundColor',C.card);

scan_lbl = @(r,t) place_label(scan_params,r,t,C);
scan_lbl(1,'距离范围：从 (m)');
scan_dist_min = uieditfield(scan_params,'numeric','Value',1,'Limits',[0.1 100]);
scan_dist_min.Layout.Row=1; scan_dist_min.Layout.Column=2;

scan_lbl(2,'距离范围：到 (m)');
scan_dist_max = uieditfield(scan_params,'numeric','Value',15,'Limits',[1 500]);
scan_dist_max.Layout.Row=2; scan_dist_max.Layout.Column=2;

scan_lbl(3,'发射功率 1 (mW)');
scan_p1 = uieditfield(scan_params,'numeric','Value',1,'Limits',[0.001 1e6]);
scan_p1.Layout.Row=3; scan_p1.Layout.Column=2;

scan_lbl(4,'发射功率 2 (mW)');
scan_p2 = uieditfield(scan_params,'numeric','Value',10,'Limits',[0 1e6]);
scan_p2.Layout.Row=4; scan_p2.Layout.Column=2;

scan_lbl(5,'发射功率 3 (mW)');
scan_p3 = uieditfield(scan_params,'numeric','Value',100,'Limits',[0 1e6]);
scan_p3.Layout.Row=5; scan_p3.Layout.Column=2;

scan_lbl(6,'孔径半径 1 (mm)');
scan_r1 = uieditfield(scan_params,'numeric','Value',0.55,'Limits',[0.01 500]);
scan_r1.Layout.Row=6; scan_r1.Layout.Column=2;

scan_lbl(7,'孔径半径 2 (mm)');
scan_r2 = uieditfield(scan_params,'numeric','Value',3,'Limits',[0 500]);
scan_r2.Layout.Row=7; scan_r2.Layout.Column=2;

scan_lbl(8,'响应度 (A/W)');
scan_resp = uieditfield(scan_params,'numeric','Value',0.30,'Limits',[0.01 2]);
scan_resp.Layout.Row=8; scan_resp.Layout.Column=2;

scan_lbl(9,'耦合效率');
scan_coup = uieditfield(scan_params,'numeric','Value',0.80,'Limits',[0.01 1]);
scan_coup.Layout.Row=9; scan_coup.Layout.Column=2;

scan_lbl(10,'噪声 RMS (µA)');
scan_noise = uieditfield(scan_params,'numeric','Value',2,'Limits',[0.001 1e6]);
scan_noise.Layout.Row=10; scan_noise.Layout.Column=2;

scan_lbl(11,'束腰半径 (mm)');
scan_w0 = uieditfield(scan_params,'numeric','Value',0.8,'Limits',[0.01 100]);
scan_w0.Layout.Row=11; scan_w0.Layout.Column=2;

scan_lbl(12,'FEC 门限（BER）');
scan_fec = uieditfield(scan_params,'numeric','Value',3.8e-3,'Limits',[1e-15 0.5],'ValueDisplayFormat','%.2e');
scan_fec.Layout.Row=12; scan_fec.Layout.Column=2;

scan_run_btn = uibutton(scan_params,'Text','▶ 运行多场景扫描', ...
    'BackgroundColor',C.accent,'FontColor',[0 0 0],'FontWeight','bold');
scan_run_btn.Layout.Row=13; scan_run_btn.Layout.Column=[1 2];
scan_run_btn.ButtonPushedFcn = @run_scan;

scan_save_btn = uibutton(scan_params,'Text','导出扫描图', ...
    'BackgroundColor',C.card,'FontColor',C.text,'Enable','off');
scan_save_btn.Layout.Row=14; scan_save_btn.Layout.Column=[1 2];
scan_save_btn.ButtonPushedFcn = @save_scan;

% 右：结果视图
scan_right = uigridlayout(scan_root,[3 1],'RowHeight',{28,'1x',140}, ...
    'BackgroundColor',C.panel);
scan_status_lbl = uilabel(scan_right,'Text','请设置参数后运行扫描', ...
    'FontColor',C.accent,'FontWeight','bold');
scan_status_lbl.Layout.Row=1;

scan_fig_tabs = uitabgroup(scan_right);
scan_fig_tabs.Layout.Row=2;
scan_ber_tab_view  = uitab(scan_fig_tabs,'Title','BER vs 距离');
scan_pwr_tab_view  = uitab(scan_fig_tabs,'Title','最低发射功率');
scan_tbl_tab_view  = uitab(scan_fig_tabs,'Title','最大链路距离');

scan_ber_ax = uiaxes(scan_ber_tab_view,'Color',C.bg,'XColor',C.mute,'YColor',C.mute);
scan_ber_ax.Position = [5 5 10 10];  % 会被 layout 覆盖
scan_pwr_ax = uiaxes(scan_pwr_tab_view,'Color',C.bg,'XColor',C.mute,'YColor',C.mute);
scan_tbl = uitable(scan_tbl_tab_view,'ColumnName',{'水体','孔径(mm)','最大距离(m)','消光系数(m⁻¹)'}, ...
    'RowName',{},'ColumnWidth',{150,80,100,120});
scan_tbl.BackgroundColor = [C.bg; C.card];

scan_range_lbl = uilabel(scan_right,'Text','', ...
    'FontColor',C.mute,'WordWrap','on','FontSize',11);
scan_range_lbl.Layout.Row=3;
scan_result = [];

% ════════════════════════════════════════════════════════════
%  BER 降低方案对比
% ════════════════════════════════════════════════════════════
ber_root = uigridlayout(ber_tab,[1 2],'ColumnWidth',{280,'1x'}, ...
    'Padding',[12 10 12 10],'BackgroundColor',C.panel,'ColumnSpacing',12);

ber_param_panel = uipanel(ber_root,'Title','接收参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.card,'ForegroundColor',C.text);
ber_params = uigridlayout(ber_param_panel,[10 2],'ColumnWidth',{'1x','1x'}, ...
    'RowHeight',repmat({28},1,10),'Padding',[10 8 10 8],'BackgroundColor',C.card);

bl = @(r,t) place_label(ber_params,r,t,C);
bl(1,'接收光功率 (µW)');
ber_P = uieditfield(ber_params,'numeric','Value',4.1,'Limits',[1e-9 1e9]);
ber_P.Layout.Row=1; ber_P.Layout.Column=2;

bl(2,'噪声 RMS (µA)');
ber_sigma = uieditfield(ber_params,'numeric','Value',2,'Limits',[1e-9 1e9]);
ber_sigma.Layout.Row=2; ber_sigma.Layout.Column=2;

bl(3,'响应度 (A/W)');
ber_R = uieditfield(ber_params,'numeric','Value',0.30,'Limits',[0.01 2]);
ber_R.Layout.Row=3; ber_R.Layout.Column=2;

bl(4,'耦合效率');
ber_eta = uieditfield(ber_params,'numeric','Value',0.80,'Limits',[0.01 1]);
ber_eta.Layout.Row=4; ber_eta.Layout.Column=2;

bl(5,'平均信道增益 h');
ber_h = uieditfield(ber_params,'numeric','Value',1.0,'Limits',[1e-6 10]);
ber_h.Layout.Row=5; ber_h.Layout.Column=2;

ber_note = uilabel(ber_params,'Text','当前项目：P_rx≈4.1 µW（3mm孔径、5m、a=0.05 b=0.5、1mW发射）', ...
    'FontColor',C.mute,'WordWrap','on','FontSize',10);
ber_note.Layout.Row=6; ber_note.Layout.Column=[1 2];

ber_run_btn = uibutton(ber_params,'Text','▶ 计算所有方案', ...
    'BackgroundColor',C.accent,'FontColor',[0 0 0],'FontWeight','bold');
ber_run_btn.Layout.Row=7; ber_run_btn.Layout.Column=[1 2];
ber_run_btn.ButtonPushedFcn = @run_ber_compare;

ber_note2 = uilabel(ber_params,'Text', ...
    '方案对比：基准OOK · DVB-S2 LDPC 1/2（实际编译码仿真）· 大孔径20mm · 自适应阈值 · PPM L=4 · 功率×10/×100', ...
    'FontColor',C.mute,'WordWrap','on','FontSize',10);
ber_note2.Layout.Row=8; ber_note2.Layout.Column=[1 2];

ber_power_scan_btn = uibutton(ber_params,'Text','功率-BER 曲线扫描', ...
    'BackgroundColor',C.card,'FontColor',C.text);
ber_power_scan_btn.Layout.Row=9; ber_power_scan_btn.Layout.Column=[1 2];
ber_power_scan_btn.ButtonPushedFcn = @run_ber_power_scan;

ber_cal_btn = uibutton(ber_params,'Text','载入标定参数 (参数/uwld_calibration.json)', ...
    'BackgroundColor',C.card,'FontColor',C.text,'Tag','uwld_ber_calibration');
ber_cal_btn.Layout.Row=10; ber_cal_btn.Layout.Column=[1 2];
ber_cal_btn.ButtonPushedFcn = @load_ber_calibration;

ber_right = uigridlayout(ber_root,[2 1],'RowHeight',{'1x',160},'BackgroundColor',C.panel);
ber_ax = uiaxes(ber_right,'Color',C.bg,'XColor',C.mute,'YColor',C.mute);
ber_ax.Layout.Row=1;
ber_table = uitable(ber_right,'ColumnName',{'方案','BER','改善 (dB)','可行性'}, ...
    'RowName',{},'ColumnWidth',{200,90,90,250});
ber_table.Layout.Row=2;
ber_table.BackgroundColor = [C.bg; C.card];

% ════════════════════════════════════════════════════════════
%  湍流统计分析
% ════════════════════════════════════════════════════════════
turb_root = uigridlayout(turb_tab,[1 2],'ColumnWidth',{300,'1x'}, ...
    'Padding',[12 10 12 10],'BackgroundColor',C.panel,'ColumnSpacing',12);

turb_param_panel = uipanel(turb_root,'Title','湍流参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.card,'ForegroundColor',C.text);
turb_params_grid = uigridlayout(turb_param_panel,[14 2],'ColumnWidth',{'1x','1x'}, ...
    'RowHeight',repmat({28},1,14),'Padding',[10 8 10 8],'BackgroundColor',C.card);

tl = @(r,t) place_label(turb_params_grid,r,t,C);
tl(1,'传播距离 (m)');
t_dist = uieditfield(turb_params_grid,'numeric','Value',5,'Limits',[0.1 1000]);
t_dist.Layout.Row=1; t_dist.Layout.Column=2;

tl(2,'波长 (nm)');
t_lam = uieditfield(turb_params_grid,'numeric','Value',532,'Limits',[300 2000]);
t_lam.Layout.Row=2; t_lam.Layout.Column=2;

tl(3,'水体折射率');
t_n = uieditfield(turb_params_grid,'numeric','Value',1.333,'Limits',[1 2]);
t_n.Layout.Row=3; t_n.Layout.Column=2;

tl(4,'温度耗散率 χₜ (K²/s)');
t_chi = uieditfield(turb_params_grid,'numeric','Value',4e-6,'Limits',[1e-12 1], ...
    'ValueDisplayFormat','%.2e');
t_chi.Layout.Row=4; t_chi.Layout.Column=2;

tl(5,'动能耗散率 ε (m²/s³)');
t_eps = uieditfield(turb_params_grid,'numeric','Value',1e-6,'Limits',[1e-12 1], ...
    'ValueDisplayFormat','%.2e');
t_eps.Layout.Row=5; t_eps.Layout.Column=2;

tl(6,'温盐参数 ω');
t_omega = uieditfield(turb_params_grid,'numeric','Value',-3,'Limits',[-5 -0.01], ...
    'Tooltip','温盐比 ω：−5 温度主导，趋近 0 盐度主导（Nikishov 谱适用范围 [−5, 0)）');
t_omega.Layout.Row=6; t_omega.Layout.Column=2;

tl(7,'接收孔径半径 (mm)');
t_ap = uieditfield(turb_params_grid,'numeric','Value',3,'Limits',[0.01 500]);
t_ap.Layout.Row=7; t_ap.Layout.Column=2;

tl(8,'接收功率 (µW)');
t_P = uieditfield(turb_params_grid,'numeric','Value',4.1,'Limits',[1e-9 1e9]);
t_P.Layout.Row=8; t_P.Layout.Column=2;

tl(9,'噪声 RMS (µA)');
t_sig = uieditfield(turb_params_grid,'numeric','Value',2,'Limits',[1e-9 1e9]);
t_sig.Layout.Row=9; t_sig.Layout.Column=2;

tl(10,'响应度 (A/W)');
t_resp = uieditfield(turb_params_grid,'numeric','Value',0.30,'Limits',[0.01 2]);
t_resp.Layout.Row=10; t_resp.Layout.Column=2;

tl(11,'耦合效率');
t_coup = uieditfield(turb_params_grid,'numeric','Value',0.80,'Limits',[0.01 1]);
t_coup.Layout.Row=11; t_coup.Layout.Column=2;

tl(12,'衰落分布模型');
t_model = uidropdown(turb_params_grid,'Items',{'自动','对数正态','Gamma-Gamma'}, ...
    'ItemsData',{'auto','lognormal','gamma_gamma'});
t_model.Layout.Row=12; t_model.Layout.Column=2;

turb_run_btn = uibutton(turb_params_grid,'Text','▶ 计算湍流统计', ...
    'BackgroundColor',C.accent,'FontColor',[0 0 0],'FontWeight','bold');
turb_run_btn.Layout.Row=13; turb_run_btn.Layout.Column=[1 2];
turb_run_btn.ButtonPushedFcn = @run_turb_stats;

turb_right = uigridlayout(turb_root,[3 1],'RowHeight',{28,'1x',160},'BackgroundColor',C.panel);
turb_status_lbl = uilabel(turb_right,'Text','请输入参数后计算','FontColor',C.accent,'FontWeight','bold');
turb_status_lbl.Layout.Row=1;

turb_view_tabs = uitabgroup(turb_right);
turb_view_tabs.Layout.Row=2;
turb_pdf_tab = uitab(turb_view_tabs,'Title','衰落概率密度');
turb_ber_tab_v = uitab(turb_view_tabs,'Title','湍流 BER 分析');
turb_pdf_ax = uiaxes(turb_pdf_tab,'Color',C.bg,'XColor',C.mute,'YColor',C.mute);
turb_ber_ax = uiaxes(turb_ber_tab_v,'Color',C.bg,'XColor',C.mute,'YColor',C.mute);

turb_summary = uitextarea(turb_right,'Editable','off','FontSize',12, ...
    'BackgroundColor',C.card,'FontColor',C.text);
turb_summary.Layout.Row=3;

% ════════════════════════════════════════════════════════════
%  底部工具栏
% ════════════════════════════════════════════════════════════
action_bar = uigridlayout(root,[1 9], ...
    'ColumnWidth',{130,145,64,120,120,120,105,30,'1x'}, ...
    'Padding',[12 0 14 0],'ColumnSpacing',8, ...
    'BackgroundColor',[0.09 0.11 0.14]);
action_bar.Layout.Row = 3;

start_btn = uibutton(action_bar,'Text','▶ 运行仿真','FontWeight','bold', ...
    'BackgroundColor',C.accent,'FontColor',[0 0 0], ...
    'Tag','uwld_start','ButtonPushedFcn',@(~,~) simulate(false));
compare_btn = uibutton(action_bar,'Text','对照 0 / 3 / 6 级', ...
    'BackgroundColor',C.card,'FontColor',C.text, ...
    'ButtonPushedFcn',@(~,~) simulate(true));
stop_btn = uibutton(action_bar,'Text','■ 停止','Enable','off', ...
    'BackgroundColor',C.err,'FontColor','white', ...
    'ButtonPushedFcn',@request_stop);
save_btn = uibutton(action_bar,'Text','导出结果','Enable','off', ...
    'BackgroundColor',C.card,'FontColor',C.text,'ButtonPushedFcn',@save_result);
import_btn = uibutton(action_bar,'Text','载入结果', ...
    'BackgroundColor',C.card,'FontColor',C.text,'ButtonPushedFcn',@load_result);
save_cfg_btn = uibutton(action_bar,'Text','保存参数', ...
    'BackgroundColor',C.card,'FontColor',C.text,'ButtonPushedFcn',@save_config);
force = uicheckbox(action_bar,'Text','强制重算','Tag','uwld_force', ...
    'FontColor',C.mute,'Value',false, ...
    'Tooltip','勾选后重新计算波动场与散射分量。');
uilabel(action_bar,'Text','','BackgroundColor',[0.09 0.11 0.14]);  % 分隔
% 底栏右侧 status 通过顶栏的 status uilabel 显示（已定义）

tabs.SelectionChangedFcn = @select_result_view;
result_views.SelectionChangedFcn = @select_result_view;

% ════════════════════════════════════════════════════════════
%  局部函数
% ════════════════════════════════════════════════════════════

    function layout = sheet(parent)
        layout = uigridlayout(parent,[2 2], ...
            'RowHeight',{'fit','1x'}, ...
            'ColumnWidth',{'1x','1x'}, ...
            'Padding',[16 12 16 12],'Scrollable','on', ...
            'BackgroundColor',C.panel);
    end

    function inner = form(parent,title_str,rows,Ci)
        panel = uipanel(parent,'Title',title_str,'FontWeight','bold','FontSize',14, ...
            'BackgroundColor',Ci.card,'ForegroundColor',Ci.text,'BorderType','line');
        inner = uigridlayout(panel,[rows+1,2], ...
            'ColumnWidth',{'1x','1x'}, ...
            'RowHeight',repmat({28},1,rows+1), ...
            'Padding',[12 8 12 8],'BackgroundColor',Ci.card);
    end

    function w = label_at(parent,row,title_str)
        w = uilabel(parent,'Text',title_str,'FontColor',C.mute);
        w.Layout.Row = row; w.Layout.Column = 1;
    end

    function note(parent,row,title_str,Ci)
        w = uilabel(parent,'Text',title_str,'FontColor',Ci.mute,'WordWrap','on');
        w.Layout.Row = row; w.Layout.Column = [1 2];
    end

    function number(parent,row,title_str,key,sc,Ci)
        label_at(parent,row,title_str);
        w = uieditfield(parent,'numeric','Value',defaults.(key)/sc, ...
            'ValueDisplayFormat','%.9g', ...
            'BackgroundColor',Ci.bg,'FontColor',Ci.text);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',sc,'numeric',true);
    end

    function choice(parent,row,title_str,key,items,values,Ci)
        label_at(parent,row,title_str);
        w = uidropdown(parent,'Items',items,'ItemsData',values,'Value',defaults.(key), ...
            'BackgroundColor',Ci.bg,'FontColor',Ci.text);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
    end

    function check(parent,row,title_str,key,Ci)
        label_at(parent,row,title_str);
        w = uicheckbox(parent,'Value',defaults.(key),'Text','启用','FontColor',Ci.text);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
    end

    function p = collect()
        p = defaults;
        ks = fieldnames(fields);
        for i = 1:numel(ks)
            info = fields.(ks{i});
            v = info.widget.Value;
            if info.numeric, v = v*info.scale; end
            p.(ks{i}) = v;
        end
    end

    function fill(p)
        ks = fieldnames(fields);
        for i = 1:numel(ks)
            k = ks{i};
            if ~isfield(p,k), continue; end
            info = fields.(k);
            v = p.(k);
            if info.numeric, v = v/info.scale; end
            info.widget.Value = v;
        end
    end

    function apply_water_preset(p)
        if isfield(fields,'absorption')
            fields.absorption.widget.Value = p.absorption;
        end
        if isfield(fields,'scattering')
            fields.scattering.widget.Value = p.scattering;
        end
        set_status(sprintf('已应用预设：%s  a=%.3f  b=%.3f', p.name, p.absorption, p.scattering));
    end

    function reset_config(~,~)
        fill(defaults);
        set_status('已恢复初始参数。');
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
        active = true; cancelled = false; progress_tick = [];
        inputs_enabled('off');
        stop_btn.Enable = 'on';
        set_status('正在计算…');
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
        stop_btn.Enable = 'off';
        inputs_enabled('on');
    end

    function inputs_enabled(state)
        start_btn.Enable = state; compare_btn.Enable = state; import_btn.Enable = state;
        force.Enable = state;
        if ~isempty(current), save_btn.Enable = state; end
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

    function request_stop(varargin)
        cancelled = true; set_status('正在停止计算…');
    end

    function close_app(~,~)
        if active, request_stop(); else
            playing = false; delete(window);
        end
    end

    function set_status(message)
        status.Text = message; status.Tooltip = message;
    end

    function show_error(err)
        set_status(err.message);
        if strcmp(window.Visible,'on')
            uialert(window,err.message,'运行提示');
        else
            warning('UWLD:App','%s',getReport(err,'extended','hyperlinks','off'));
        end
    end

    % ── 多场景扫描回调 ────────────────────────────────────
    function run_scan(~,~)
        scan_run_btn.Enable = 'off';
        scan_status_lbl.Text = '正在计算…';
        drawnow
        try
            opts_s = struct();
            opts_s.dist_range = [scan_dist_min.Value scan_dist_max.Value 0.5];
            pts = [scan_p1.Value scan_p2.Value scan_p3.Value] * 1e-3;
            opts_s.P_tx_W = pts(pts > 0);
            r_arr = [scan_r1.Value scan_r2.Value] * 1e-3;
            opts_s.apertures_m = r_arr(r_arr > 0);
            opts_s.w0_m = scan_w0.Value * 1e-3;
            scan_result = uwld_scenario_scan(opts_s);
            % 覆盖 responsivity/coupling/noise 到结果里供绘图
            scan_result.responsivity = scan_resp.Value;
            scan_result.coupling = scan_coup.Value;
            scan_result.sigma_n = scan_noise.Value * 1e-6;
            scan_result.fec = scan_fec.Value;
            draw_scan_results();
            scan_save_btn.Enable = 'on';
            scan_status_lbl.Text = sprintf('扫描完成：%d 种水质 × %d 孔径 × %d 个距离点', ...
                numel(scan_result.water), numel(scan_result.apertures_m), numel(scan_result.dist_m));
        catch err
            scan_status_lbl.Text = '扫描失败：' + string(err.message);
        end
        scan_run_btn.Enable = 'on';
    end

    function draw_scan_results()
        if isempty(scan_result), return; end
        R = scan_result;
        colors = lines(numel(R.water));
        d = R.dist_m;
        % BER vs 距离（第一个孔径，所有功率中最大的）
        cla(scan_ber_ax);
        hold(scan_ber_ax,'on');
        pi_max = size(R.ber,4);
        for wi = 1:numel(R.water)
            ber_line = squeeze(R.ber(wi,1,:,pi_max));
            semilogy(scan_ber_ax, d, ber_line, ...
                'Color',colors(wi,:),'LineWidth',1.8, ...
                'DisplayName',R.water(wi).name);
        end
        yline(scan_ber_ax, scan_fec.Value, 'w--', ...
            sprintf('FEC %.0e',scan_fec.Value),'LineWidth',1.2);
        hold(scan_ber_ax,'off');
        scan_ber_ax.YScale = 'log';
        xlabel(scan_ber_ax,'距离 (m)','Color',C.mute);
        ylabel(scan_ber_ax,'BER','Color',C.mute);
        title(scan_ber_ax,sprintf('BER vs 距离（孔径 %.2f mm，P_tx=%.0f mW）', ...
            R.apertures_m(1)*1e3, R.P_tx_W(end)*1e3),'Color',C.text);
        grid(scan_ber_ax,'on'); legend(scan_ber_ax,'Location','best','TextColor',C.text);

        % 最低发射功率
        cla(scan_pwr_ax);
        hold(scan_pwr_ax,'on');
        fec = scan_fec.Value;
        sigma_n2 = scan_result.sigma_n;
        R_det = scan_result.responsivity;
        eta2 = scan_result.coupling;
        lambda = 532e-9; n2 = 1.333;
        w0_2 = scan_w0.Value * 1e-3;
        zR2 = pi * w0_2^2 / lambda * n2;
        I_min = 2*sqrt(2)*sigma_n2 * erfcinv(2*fec);
        for wi = 1:numel(R.water)
            c_ext2 = R.water(wi).absorption + R.water(wi).scattering;
            r_rx2 = R.apertures_m(end);
            Pmin = zeros(size(d));
            for di = 1:numel(d)
                z2 = d(di);
                wz2 = w0_2 * sqrt(1+(z2/zR2)^2);
                eta_ap2 = 1 - exp(-2*r_rx2^2/wz2^2);
                att2 = exp(-c_ext2*z2);
                Pmin(di) = I_min / (R_det * eta2 * eta_ap2 * att2);
            end
            semilogy(scan_pwr_ax, d, Pmin*1e3, ...
                'Color',colors(wi,:),'LineWidth',1.8,'DisplayName',R.water(wi).name);
        end
        hold(scan_pwr_ax,'off');
        xlabel(scan_pwr_ax,'距离 (m)','Color',C.mute);
        ylabel(scan_pwr_ax,'最低发射功率 (mW)','Color',C.mute);
        title(scan_pwr_ax,sprintf('达到 BER < %.0e 所需最低发射功率',fec),'Color',C.text);
        grid(scan_pwr_ax,'on'); legend(scan_pwr_ax,'Location','best','TextColor',C.text);
        scan_pwr_ax.YScale = 'log';
        yline(scan_pwr_ax,1,'w:','1 mW','LineWidth',1);
        yline(scan_pwr_ax,100,'w--','100 mW','LineWidth',1);

        % 最大链路距离表
        rows_data = {};
        for wi = 1:numel(R.water)
            for ri = 1:numel(R.apertures_m)
                rows_data(end+1,:) = { ...
                    R.water(wi).name, ...
                    sprintf('%.2f',R.apertures_m(ri)*1e3), ...
                    sprintf('%.1f',R.max_range_m(wi,ri)), ...
                    sprintf('%.3f',R.water(wi).absorption+R.water(wi).scattering)};
            end
        end
        scan_tbl.Data = rows_data;

        % 文字摘要
        lines_text = {};
        for wi = 1:numel(R.water)
            lines_text{end+1} = sprintf('%s：最大链路距离 %.1f m（孔径 %.2f mm，P_tx=%.0f mW）', ...
                R.water(wi).name, R.max_range_m(wi,end), R.apertures_m(end)*1e3, R.P_tx_W(end)*1e3);
        end
        scan_range_lbl.Text = strjoin(lines_text, '    ');
    end

    function save_scan(~,~)
        if isempty(scan_result), return; end
        [fname,fdir] = uiputfile('*.png','保存多场景扫描图','多场景链路预算.png');
        if isequal(fname,0), return; end
        try
            exportgraphics(scan_ber_ax,fullfile(fdir,fname),'Resolution',200);
            set_status('已保存多场景扫描图');
        catch err
            show_error(err);
        end
    end

    % ── BER 降低方案回调 ──────────────────────────────────
    function run_ber_compare(~,~)
        ber_run_btn.Enable = 'off'; drawnow;
        try
            opts_b = struct();
            opts_b.responsivity = ber_R.Value;
            opts_b.coupling = ber_eta.Value;
            opts_b.h_avg = ber_h.Value;
            res = uwld_ber_mitigation(ber_P.Value*1e-6, ber_sigma.Value*1e-6, opts_b);
            draw_ber_compare(res);
        catch err
            show_error(err);
        end
        ber_run_btn.Enable = 'on';
    end

    function draw_ber_compare(res)
        cla(ber_ax);
        n = numel(res.methods);
        bar_colors = lines(n);
        b = bar(ber_ax, 1:n, max(res.bers, 1e-20));
        ber_ax.YScale = 'log';
        ber_ax.XTick = 1:n;
        ber_ax.XTickLabel = cellfun(@(x) strrep(x,'（','\n('), res.methods,'UniformOutput',false);
        xlabel(ber_ax,'方案','Color',C.mute);
        ylabel(ber_ax,'BER','Color',C.mute);
        title(ber_ax,sprintf('BER 降低方案对比（P_{rx}=%.2f µW，σ=%.0f µA）', ...
            res.P_rx_W*1e6, res.sigma_n*1e6),'Color',C.text);
        yline(ber_ax,res.fec_threshold,'w--', ...
            sprintf('FEC %.0e',res.fec_threshold),'LineWidth',1.5);
        grid(ber_ax,'on');

        % 表格
        tbl_data = cell(n,4);
        for i = 1:n
            b_i = res.bers(i);
            if b_i < 1e-14
                ber_str = '< 1e-14（FEC后无误）';
            else
                ber_str = sprintf('%.3e', b_i);
            end
            if res.gains_dB(i) < 0.01
                gain_str = '—';
            elseif isinf(res.gains_dB(i))
                gain_str = '∞';
            else
                gain_str = sprintf('+%.1f dB', res.gains_dB(i));
            end
            if b_i < res.fec_threshold
                feasible = '✔ 可用（FEC 可纠错）';
            elseif b_i < 0.1
                feasible = '△ 需加FEC';
            else
                feasible = '✗ BER 过高';
            end
            tbl_data(i,:) = {res.methods{i}, ber_str, gain_str, feasible};
        end
        ber_table.Data = tbl_data;

        % 推荐方案用 status
        set_status(['BER方案推荐：' res.recommendation]);
    end

    function load_ber_calibration(~,~)
        try
            cal = uwld_calibration();
            ber_R.Value = cal.responsivity_a_w;
            ber_eta.Value = cal.coupling;
            ber_sigma.Value = cal.decision_noise_rms_a * 1e6;
            if cal.calibrated
                set_status(sprintf('已载入实测标定（%s）：R=%.3g A/W，η=%.3g，σ=%.3g µA', ...
                    cal.calibration_date, cal.responsivity_a_w, cal.coupling, cal.decision_noise_rms_a*1e6));
            else
                set_status(sprintf('标定文件未填写标定日期，仍为模型默认值：R=%.3g A/W，η=%.3g，σ=%.3g µA', ...
                    cal.responsivity_a_w, cal.coupling, cal.decision_noise_rms_a*1e6));
            end
        catch err
            show_error(err);
        end
    end

    function run_ber_power_scan(~,~)
        ber_power_scan_btn.Enable = 'off'; drawnow;
        try
            P_scan = logspace(-9, -2, 200);  % 1 nW ~ 10 mW
            opts_b = struct('responsivity',ber_R.Value,'coupling',ber_eta.Value,'h_avg',ber_h.Value);
            sigma_s = ber_sigma.Value * 1e-6;
            R_s = ber_R.Value; eta_s = ber_eta.Value; h_s = ber_h.Value;
            ber_base = 0.5 * erfc(R_s*eta_s*2*P_scan*h_s ./ (2*sqrt(2)*sigma_s));
            ber_ppm4 = 0.5 * erfc(sqrt(2)*R_s*eta_s*2*P_scan*h_s*2 ./ (2*sqrt(2)*sigma_s));

            cla(ber_ax);
            hold(ber_ax,'on');
            semilogy(ber_ax, P_scan*1e6, ber_base,  'Color',C.accent, 'LineWidth',2,'DisplayName','基准OOK');
            semilogy(ber_ax, P_scan*1e6, ber_ppm4, 'Color',C.green,  'LineWidth',2,'DisplayName','PPM L=4');
            yline(ber_ax, 3.8e-3, 'w--','FEC 3.8e-3','LineWidth',1.5);
            xline(ber_ax, ber_P.Value, "-", sprintf('当前 %.1f µW',ber_P.Value),'LineWidth',1.5,'Color',C.warn);
            hold(ber_ax,'off');
            ber_ax.YScale = 'log'; grid(ber_ax,'on');
            xlabel(ber_ax,'接收功率 (µW)','Color',C.mute);
            ylabel(ber_ax,'BER','Color',C.mute);
            title(ber_ax,'功率-BER 曲线','Color',C.text);
            legend(ber_ax,'Location','best','TextColor',C.text);
            set_status('功率-BER 曲线已绘制');
        catch err
            show_error(err);
        end
        ber_power_scan_btn.Enable = 'on';
    end

    % ── 湍流统计回调 ──────────────────────────────────────
    function run_turb_stats(~,~)
        turb_run_btn.Enable = 'off'; drawnow;
        try
            tp = struct();
            tp.distance_m     = t_dist.Value;
            tp.wavelength_m   = t_lam.Value * 1e-9;
            tp.water_index    = t_n.Value;
            tp.chi_t          = t_chi.Value;
            tp.epsilon        = t_eps.Value;
            tp.omega          = t_omega.Value;
            tp.aperture_m     = t_ap.Value * 1e-3;
            tp.power_w        = t_P.Value * 1e-6;
            tp.sigma_a        = t_sig.Value * 1e-6;
            tp.responsivity   = t_resp.Value;
            tp.coupling       = t_coup.Value;
            tp.turbulence_model = t_model.Value;
            ts = uwld_turbulence_stats(tp);
            draw_turb_results(ts, tp);
            turb_status_lbl.Text = sprintf('%s  σ_R²=%.3g  σ_I²=%.3g  平均BER=%.3e  模型：%s', ...
                ts.regime, ts.sigma_R2, ts.sigma_I2, ts.avg_ber, ts.model);
            if ~ts.rytov_valid
                turb_status_lbl.Text = turb_status_lbl.Text + "  ⚠ σ_R²≥1，一阶 Rytov 结果仅作量级参考";
                turb_status_lbl.FontColor = C.warn;
            else
                turb_status_lbl.FontColor = C.accent;
            end
        catch err
            turb_status_lbl.Text = '计算失败：' + string(err.message);
        end
        turb_run_btn.Enable = 'on';
    end

    function draw_turb_results(ts, tp)
        % PDF
        cla(turb_pdf_ax);
        h_samp = ts.fading_samples;
        edges = linspace(0, min(max(h_samp),5), 80);
        histogram(turb_pdf_ax, h_samp, edges, ...
            'FaceColor',C.accent,'FaceAlpha',0.75,'EdgeColor','none', ...
            'Normalization','pdf');
        xlabel(turb_pdf_ax,'归一化光强 h','Color',C.mute);
        ylabel(turb_pdf_ax,'概率密度','Color',C.mute);
        title(turb_pdf_ax,sprintf('%s 衰落分布（%s，σ_R²=%.3g）', ...
            ts.regime, ts.model, ts.sigma_R2),'Color',C.text);
        grid(turb_pdf_ax,'on');

        % BER vs C_n² 参数化
        cla(turb_ber_ax);
        chi_range = logspace(-10,-4,25);
        ber_range = zeros(size(chi_range));
        for ci = 1:numel(chi_range)
            tp2 = tp; tp2.chi_t = chi_range(ci);
            ts2 = uwld_turbulence_stats(tp2);
            ber_range(ci) = ts2.avg_ber;
        end
        hold(turb_ber_ax,'on');
        loglog(turb_ber_ax, chi_range, ber_range, 'Color',C.accent,'LineWidth',2);
        xline(turb_ber_ax, tp.chi_t, "-", sprintf('当前 χ_t=%.0e',tp.chi_t),'LineWidth',1.5,'Color',C.warn);
        yline(turb_ber_ax, 3.8e-3, 'w--','FEC 门限','LineWidth',1.2);
        hold(turb_ber_ax,'off');
        grid(turb_ber_ax,'on');
        xlabel(turb_ber_ax,'温度耗散率 χ_t (K²/s)','Color',C.mute);
        ylabel(turb_ber_ax,'平均 BER','Color',C.mute);
        title(turb_ber_ax,'BER vs 湍流强度（χ_t 扫描）','Color',C.text);

        % 文字摘要
        turb_summary.Value = { ...
            sprintf('折射率谱：%s，Kolmogorov 微尺度 η = %.3g mm', ts.spectrum, ts.eta_m*1e3), ...
            sprintf('平面波 Rytov 闪烁（点接收）σ_R² = %.4g；等效 C_n² = %.3e m^{-2/3}', ts.sigma_R2, ts.C_n2), ...
            sprintf('孔径平均闪烁  σ_I²(Rytov) = %.4g（A = %.4g）；所选分布 σ_I² = %.4g', ...
                ts.sigma_I2_rytov, ts.A_factor, ts.sigma_I2), ...
            sprintf('菲涅尔尺度  ρ_F = %.4g mm', ts.fresnel_m*1e3), ...
            sprintf('湍流强度分类：%s', ts.regime), ...
            sprintf('衰落分布模型：%s', ts.model), ...
            sprintf('无湍流 BER = %.3e', ts.ber_no_fading), ...
            sprintf('有湍流平均 BER = %.3e', ts.avg_ber), ...
            sprintf('湍流 BER 惩罚 = %.2f dB', ts.ber_penalty_dB)};
    end

    % ── 仿真结果视图（保留原有逻辑）────────────────────────
    function select_result_view(varargin)
        if tabs.SelectedTab ~= out, playing = false; return; end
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

    function use_result(data,folder)
        if ~iscell(data), data = {data}; end
        current = data;
        loaded_folder = string(folder);
        set_link_runs(current);
        playing = false;
        spot_key = {}; trend_key = []; camera_key = {}; trajectory_key = [];
        mode_result.Items = cellfun(@(r) sprintf('%d 级',r.parameters.subharmonic_levels), ...
            current,'UniformOutput',false);
        mode_result.ItemsData = 1:numel(current);
        mode_result.Value = 1; mode_result.Enable = 'on';
        seed_result.Enable = 'on'; frame_result.Enable = 'on';
        dose.Enable = 'on'; camera_noise.Enable = 'on'; refresh_button.Enable = 'on';
        result_views.SelectedTab = overview;
        tabs.SelectedTab = out;
        change_result();
        select_result_view();
        save_btn.Enable = 'on';
    end

    function change_result(varargin)
        playing = false;
        r = current{mode_result.Value};
        seed_result.Items = cellstr(string(r.wave_seeds));
        seed_result.ItemsData = 1:numel(r.wave_seeds);
        seed_result.Value = 1; frame_result.Value = 1;
        frame_result.Limits = [1 max(2,numel(r.time_s))];
        play_button.Enable = matlab.lang.OnOffSwitchState(numel(r.time_s)>1);
        physics = sprintf('%.6g m · %.6g nm',r.parameters.distance_m,1e9*r.parameters.wavelength_m);
        if strlength(loaded_folder)==0
            result_source.Text = '本次运行 · '+string(physics);
            result_source.Tooltip = result_source.Text;
        else
            [~,fn,fe] = fileparts(loaded_folder);
            fn = fn+fe; if strlength(fn)>36, fn = extractBefore(fn,36)+'…'; end
            result_source.Text = '已载入 · '+string(physics)+' · '+fn;
            result_source.Tooltip = '已载入 · '+string(physics)+newline+loaded_folder;
        end
        change_frame();
    end

    function change_frame(varargin)
        if isempty(current)||tabs.SelectedTab~=out||result_views.SelectedTab==receiver, return; end
        idx = mode_result.Value; r = current{idx};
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
        playing = false; change_frame();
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
                    im = r.scattering.map_half_se_w; x = half_axis(x);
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
        names_ap = strings(1,numel(r.aperture_radii_m));
        for i = 1:numel(names_ap)
            names_ap(i) = sprintf('半径 %.3g mm',r.aperture_radii_m(i)*1e3);
            plot(power_ax,r.time_s,1e6*m.("aperture"+i+"_joint_w"),'-o', ...
                'MarkerSize',3,'DisplayName',names_ap(i));
        end
        hold(power_ax,'off')
        power_marker = xline(power_ax,r.time_s(1),'--','Color',[.5 .6 .7], ...
            'HandleVisibility','off','Tag','uwld_power_frame');
        xlabel(power_ax,'时间 (s)'); ylabel(power_ax,'接收功率 (µW)');
        title(power_ax,'孔径接收功率'); grid(power_ax,'on');
        legend(power_ax,'Location','best');
        st = r.series{sidx};
        lines_txt = compose('%s，平均 %.4g µW，标准差 %.4g µW，闪烁指数 %.4g', ...
            names_ap(:),st.mean_w(:)*1e6,st.sd_w(:)*1e6,st.scintillation(:));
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
        summary_txt = [center_line; strjoin(lines_txt,"    |    "); precision];
        if isfield(r,'execution')
            timing = r.execution;
            summary_txt(end+1) = sprintf('用时 %.2f 秒 · 波动场缓存命中 %d/%d · 散射缓存 %s', ...
                timing.elapsed_s,nnz(timing.wave_cache_hits),numel(timing.wave_cache_hits), ...
                cache_message(timing.scatter_cache_hit,r.parameters));
        end
        summary_view.Value = summary_txt;
        trend_key = next;
    end

    function refresh_camera(varargin)
        camera_key = {}; change_frame();
    end

    function update_camera(r,idx,sidx,j)
        next = {idx,sidx,j,dose.Value,camera_noise.Value};
        if isequal(camera_key,next), return; end
        data = r.waves{sidx}.ballistic_map_w(:,:,j)+r.scattering.map_w;
        [camera_data,camera_x] = plot_grid(data,r.x_m,r.parameters.display);
        camera = uwld_localize(camera_data,camera_x,struct('dose',dose.Value,'seed',r.wave_seeds(sidx), ...
            'level',r.parameters.subharmonic_levels,'noise_enabled',camera_noise.Value),j);
        camera_artist = update_image(camera_ax,camera_artist,camera_x,camera.image_e,'相机观测 (电子数)');
        if isempty(truth_artist)||~isgraphics(truth_artist)
            truth_artist = line(camera_ax,NaN,NaN,'Color','w','Marker','+', ...
                'LineStyle','none','MarkerSize',12,'LineWidth',1.6,'DisplayName','物理光斑质心');
            estimate_artist = line(camera_ax,NaN,NaN,'Color','c','Marker','x', ...
                'LineStyle','none','MarkerSize',9,'LineWidth',1.5,'DisplayName','相机估计质心');
        end
        set(truth_artist,'XData',1000*camera.truth_m(1),'YData',1000*camera.truth_m(2));
        set(estimate_artist,'XData',1000*camera.estimates_m(:,1),'YData',1000*camera.estimates_m(:,2));
        m = r.waves{sidx}.metrics;
        if isempty(trajectory_artist)||~isgraphics(trajectory_artist)
            trajectory_artist = line(center_ax,NaN,NaN,'Color',C.accent);
            trajectory_marker = line(center_ax,NaN,NaN,'Marker','o','LineStyle','none', ...
                'Color',C.err,'LineWidth',1.4,'Tag','uwld_center_frame');
            axis(center_ax,'equal'); grid(center_ax,'on');
            xlabel(center_ax,'x (mm)'); ylabel(center_ax,'y (mm)');
            title(center_ax,'物理质心轨迹');
        end
        if ~isequal(trajectory_key,[idx,sidx])
            set(trajectory_artist,'XData',1000*m.center_x_m,'YData',1000*m.center_y_m);
            trajectory_key = [idx,sidx];
        end
        set(trajectory_marker,'XData',1000*m.center_x_m(j),'YData',1000*m.center_y_m(j));
        location_view.Text = sprintf('＋ 参考 · × 估计   |   全窗误差 %.3g px · 连通域误差 %.3g px',camera.error_px);
        location_view.Tooltip = sprintf('参考质心 x/y = %.5g / %.5g mm。',1000*camera.truth_m);
        camera_key = next;
    end

    function play_frames(varargin)
        if isempty(current), return; end
        if playing, playing = false; return; end
        playing = true; play_button.Text = '‖ 暂停';
        r = current{mode_result.Value};
        first = frame_result.Value;
        if first==numel(r.time_s), first = 1; end
        for j = first:numel(r.time_s)
            if ~isvalid(window)||~playing||tabs.SelectedTab~=out||result_views.SelectedTab~=overview
                break
            end
            lap = tic;
            frame_result.Value = j; change_frame();
            pause(max(.001,max(.04,1/r.parameters.fps)-toc(lap)))
        end
        playing = false;
        if isvalid(window), play_button.Text = '▶ 播放'; end
    end

    function save_result(~,~)
        parent = uigetdir(fullfile(fileparts(mfilename('fullpath'))),'选择结果输出目录');
        if isequal(parent,0), return; end
        try
            dest = uwld_export(current,parent);
            set_status("结果已保存到 "+dest);
        catch err, show_error(err);
        end
    end

    function save_image(~,~)
        if isempty(current), return; end
        [name,folder] = uiputfile('*.png','保存当前光斑图','光斑.png');
        if isequal(name,0), return; end
        try
            exportgraphics(image_ax,fullfile(folder,name),'Resolution',180);
            set_status('已保存光斑图');
        catch err, show_error(err);
        end
    end

    function load_result(~,~)
        folder = uigetdir(fullfile(fileparts(mfilename('fullpath'))),'选择仿真结果目录');
        if isequal(folder,0), return; end
        try
            runs = uwld_load_results(folder);
            use_result(runs,folder);
            set_status('已载入结果');
        catch err, show_error(err);
        end
    end
end  % uwld_app

% ════════════════════════════════════════════════════════════
%  模块级辅助函数
% ════════════════════════════════════════════════════════════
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
if isempty(artist)||~isgraphics(artist)
    artist = imagesc(ax,bounds,bounds,data);
    ax.YDir = 'normal'; axis(ax,'image');
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    colormap(ax,'hot'); colorbar(ax);
else
    if ~isequal(artist.XData,bounds)||~isequal(size(artist.CData),size(data))
        set(artist,'XData',bounds,'YData',bounds,'CData',data); axis(ax,'image');
    else
        artist.CData = data;
    end
end
if ~strcmp(ax.Title.String,label), ax.Title.String = label; end
end

function update_scale(ax,data,logarithmic)
if logarithmic
    positive = data(isfinite(data)&data>0);
    if ~isempty(positive)
        upper = max(positive); lower = max(min(positive),upper*1e-9);
        ax.CLim = [min(lower,upper/2),upper];
        if ~strcmp(ax.ColorScale,'log'), ax.ColorScale = 'log'; end
        return
    end
end
if ~strcmp(ax.ColorScale,'linear'), ax.ColorScale = 'linear'; end
if ~strcmp(ax.CLimMode,'auto'), ax.CLimMode = 'auto'; end
end

function message = cache_message(hit,p)
if strcmp(p.mode,'preview')||~p.mie||p.scattering==0, message = '无需计算';
elseif hit, message = '命中';
else, message = '未命中';
end
end

function write_json(path,document)
[f,reason] = fopen(path,'w','n','UTF-8');
assert(f>=0,'%s',reason);
cleanup = onCleanup(@() fclose(f)); %#ok<NASGU>
fprintf(f,'%s\n',jsonencode(document,'PrettyPrint',true));
end

function w = place_label(parent,row,txt,C)
w = uilabel(parent,'Text',txt,'FontColor',C.mute);
w.Layout.Row = row; w.Layout.Column = 1;
end
