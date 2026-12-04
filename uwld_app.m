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
receiver_hint = [];
fields = struct;
parameter_help = uwld_parameter_help();
parameter_labels = struct();
extra_profiles = struct();
profile_buttons = struct();
sampling_readout = [];
analysis_geometry = [];
analysis_nu = defaults.nu;

C = uwld_ui_theme();
screen = get(groot,'ScreenSize');
width = min(1456,screen(3)-44);
height = min(880,screen(4)-98);
window = uifigure('Name','UWLD · 水下激光通信仿真', ...
    'Position',[max(1,round((screen(3)-width)/2)),max(36,round((screen(4)-height)/2)),width,height], ...
    'Color',C.bg,'Visible','off');
window.CloseRequestFcn = @close_app;

root = uigridlayout(window,[2 2],'RowHeight',{68,'1x'}, ...
    'ColumnWidth',{174,'1x'},'Padding',[0 0 0 0], ...
    'RowSpacing',0,'ColumnSpacing',0,'BackgroundColor',C.bg);

sidebar = uigridlayout(root,[7 1],'RowHeight',{38,27,17,42,42,42,'1x'}, ...
    'Padding',[12 24 12 18],'RowSpacing',6,'BackgroundColor',C.navy);
sidebar.Layout.Row = [1 2]; sidebar.Layout.Column = 1;
uilabel(sidebar,'Text','UWLD','FontName',C.font,'FontSize',27, ...
    'FontWeight','bold','FontColor',C.white);
uilabel(sidebar,'Text','水下激光通信仿真','FontName',C.font,'FontSize',12, ...
    'FontColor',C.nav_text);

head = uigridlayout(root,[1 3],'ColumnWidth',{'1x',12,114}, ...
    'Padding',[22 16 20 16],'ColumnSpacing',8,'BackgroundColor',C.bg);
head.Layout.Row = 1; head.Layout.Column = 2;
page_title = uilabel(head,'FontSize',23,'FontWeight','bold','FontColor',C.text);
reset_btn_head = uibutton(head,'Text','恢复默认参数', ...
    'BackgroundColor',C.white,'FontColor',C.text,'ButtonPushedFcn',@reset_config);
reset_btn_head.Layout.Column = 3;

deck = uigridlayout(root,[1 1],'Padding',[18 0 18 0],'BackgroundColor',C.bg);
deck.Layout.Row = 2; deck.Layout.Column = 2;
page_names = ["仿真设置","仿真结果","分析工具"];
page_keys = ["setup","results","analysis"];
pages = gobjects(size(page_names));
nav = gobjects(size(page_names));
for k = 1:numel(page_names)
    pages(k) = uipanel(deck,'BorderType','none','BackgroundColor',C.panel, ...
        'Visible','off','Tag',"uwld_"+page_keys(k)+"_tab");
    pages(k).Layout.Row = 1; pages(k).Layout.Column = 1;
    nav(k) = uibutton(sidebar,'Text',page_names(k),'Tag',"uwld_nav_"+page_keys(k), ...
        'FontName',C.font,'FontSize',14,'BackgroundColor',C.navy,'FontColor',C.nav_text, ...
        'ButtonPushedFcn',@(~,~) open_page(k));
    nav(k).Layout.Row = k+3;
end
active_page = 1;
setup = pages(1);
out = pages(2);
analysis_tools = pages(3);
setup_layout = uigridlayout(setup,[2 1],'RowHeight',{'1x',62}, ...
    'Padding',[0 0 0 0],'RowSpacing',0,'BackgroundColor',C.bg);
setup_views = uitabgroup(setup_layout);
setup_views.Layout.Row = 1;
src = uitab(setup_views,'Title','发射端','Tag','uwld_setup_tx');
chan = uitab(setup_views,'Title','信道','Tag','uwld_setup_channel');
rx = uitab(setup_views,'Title','接收光学','Tag','uwld_setup_rx');
comm = uitab(setup_views,'Title','通信与噪声','Tag','uwld_setup_comm');
advanced = uitab(setup_views,'Title','数值与运行','Tag','uwld_setup_numeric');
guide = uitab(setup_views,'Title','参数说明','Tag','uwld_setup_guide');
analysis_views = uitabgroup(page_content(analysis_tools));
scan_tab = uitab(analysis_views,'Title','距离与功率');
ber_tab = uitab(analysis_views,'Title','BER 方案');
turb_tab = uitab(analysis_views,'Title','湍流统计');
malaga_tab = uitab(analysis_views,'Title','Málaga 拟合');
experiments_tab = uitab(analysis_views,'Title','研究工具');

% ════════════════════════════════════════════════════════════
% 发射端（各参数的含义与公式见悬停提示和「参数说明」页）
g = sheet(src,5);
g1 = form(g,'激光与光束',3,C);
number(g1,1,'真空波长 (nm)','wavelength_m',1e-9,C);
number(g1,2,'“1”电平发射功率 (mW)','input_w',1e-3,C);
number(g1,3,'束腰半径 (mm)','waist_m',1e-3,C);
g2 = form(g,'发射位置与指向',5,C);
number(g2,1,'位置 x (mm)','source_x_m',1e-3,C);
number(g2,2,'位置 y (mm)','source_y_m',1e-3,C);
number(g2,3,'倾角 x (mrad)','tilt_x_rad',1e-3,C);
number(g2,4,'倾角 y (mrad)','tilt_y_rad',1e-3,C);
profile_button(g2,5,'时变平台指向','pointing_series');

% 信道
channel_views = uitabgroup(page_content(chan));
water_tab = uitab(channel_views,'Title','水体与散射');
motion_tab = uitab(channel_views,'Title','湍流与运动');
spectrum_tab = uitab(channel_views,'Title','谱型与方向性');
g = sheet(water_tab,9);
g1 = form(g,'距离与水体',7,C);
number(g1,1,'传播距离 (m)','distance_m',1,C);
number(g1,2,'水体折射率','water_index',1,C);
label_at(g1,3,'水体预设');
presets = uwld_water_presets();
water_choice = uidropdown(g1,'Items',[{'选择后填入 a、b'}, {presets.name}], ...
    'ItemsData',0:numel(presets),'Value',0,'Tag','uwld_water_preset','FontSize',13, ...
    'BackgroundColor',C.input,'FontColor',C.text,'ValueChangedFcn',@apply_water_preset);
water_choice.Layout.Row = 3; water_choice.Layout.Column = 2;
register_help(water_choice,'water_preset','水体预设');
number(g1,4,'吸收系数 a (m⁻¹)','absorption',1,C);
number(g1,5,'散射系数 b (m⁻¹)','scattering',1,C);
check(g1,6,'颗粒散射','mie',C);
label_at(g1,7,'接收面束宽等派生量');
derived_btn = uibutton(g1,'Text','查看','ButtonPushedFcn',@show_derived, ...
    'Tag','uwld_show_derived','Tooltip','按当前参数估算接收面束半径、湍流尺度和闪烁参考值。');
style_secondary(derived_btn);
derived_btn.Layout.Row=7; derived_btn.Layout.Column=2;

g2 = form(g,'散射角分布',9,C);
choice(g2,1,'颗粒相函数','phase_kind',{'Mie','Petzold 平均颗粒','自带实测角分布'}, ...
    {'mie','petzold','measured'},C);
number(g2,2,'颗粒直径 (µm)','diameter_m',1e-6,C);
number(g2,3,'颗粒折射率（实部）','particle_n',1,C);
number(g2,4,'颗粒折射率（虚部）','particle_k',1,C);
number(g2,5,'气泡占散射的比例','bubble_fraction',1,C);
number(g2,6,'气泡直径 (µm)','bubble_diameter_m',1e-6,C);
number(g2,7,'气泡折射率','bubble_n',1,C);
profile_button(g2,8,'粒径分布表','particle_distribution');
profile_button(g2,9,'自定义相函数表','petzold_table');

g = sheet(motion_tab,6);
g1 = form(g,'湍流强度',6,C);
check(g1,1,'动态湍流','turbulence',C);
number(g1,2,'温度耗散率 χₜ (K²/s)','chi_t',1,C);
number(g1,3,'动能耗散率 ε (m²/s³)','epsilon',1,C);
number(g1,4,'运动黏度 ν (m²/s)','nu',1,C);
number(g1,5,'温盐比 ω','omega',1,C);
profile_button(g1,6,'沿程湍流剖面','phase_profile');
g2 = form(g,'湍流的横向漂移',3,C);
choice(g2,1,'漂移速度','velocity_mode',{'分层剖面','均匀速度'},{'profile','uniform'},C);
number(g2,2,'均匀速度 x (mm/s)','vx_m_s',1e-3,C);
number(g2,3,'均匀速度 y (mm/s)','vy_m_s',1e-3,C);

g = sheet(spectrum_tab,4);
g1 = form(g,'湍流谱',2,C);
choice(g1,1,'谱型','turbulence_spectrum', ...
    {'Nikishov 型海洋谱','Kolmogorov 谱','修正 von Kármán 谱'}, ...
    {'nikishov','kolmogorov','von_karman'},C);
choice(g1,2,'谱归一化','spectrum_normalization', ...
    {'二维屏谱','三维体谱切片'},{'screen','volume'},C);
g2 = form(g,'涡旋形状与方向',4,C);
ratio_field = number(g2,1,'各向异性轴比','anisotropy_ratio',1,C);
ratio_field.Limits = [realmin Inf];
number(g2,2,'横轴尺度比','eddy_transverse_scale',1,C);
tilt_field = number(g2,3,'涡旋轴倾角 (°)','eddy_tilt_deg',1,C);
tilt_field.Limits = [0 90];
number(g2,4,'涡旋轴方位角 (°)','eddy_azimuth_deg',1,C);

% 接收光学
g = sheet(rx,4);
g1 = form(g,'接收孔径',4,C);
number(g1,1,'主孔径半径 (mm)','main_radius_m',1e-3,C);
check(g1,2,'对照孔径','dual',C);
number(g1,3,'对照孔径半径 (mm)','comparison_radius_m',1e-3,C);
number(g1,4,'视场半角 (°)','fov_deg',1,C);
g2 = form(g,'结果显示',1,C);
choice(g2,1,'光斑显示网格','display',{'半网格（2×2 合并）','原生网格'},{'half','native'},C);

% 通信与噪声：左列为调制编码与光电转换，右列为判决噪声。调制、编码与 OFDM 参数随案例保存，
% 只影响回放（不进入光学仿真和缓存），回放页从这里取初值。
g = uigridlayout(comm,[2 2],'RowHeight',{(64+40*7)+14+(64+40*4),'1x'},'ColumnWidth',{'1x','1x'}, ...
    'Padding',[16 16 16 12],'ColumnSpacing',18,'RowSpacing',0,'Scrollable','on', ...
    'BackgroundColor',C.panel);
comm_left = uigridlayout(g,[2 1],'RowHeight',{64+40*7,64+40*4},'RowSpacing',14, ...
    'Padding',[0 0 0 0],'BackgroundColor',C.panel);
comm_left.Layout.Row = 1; comm_left.Layout.Column = 1;
comm_right = uigridlayout(g,[2 1],'RowHeight',{64+40*8,'1x'},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
comm_right.Layout.Row = 1; comm_right.Layout.Column = 2;
g1 = form(comm_left,'调制与编码',7,C);
choice(g1,1,'调制方式','modulation',{'OOK','4-PAM','8-PAM','2-PPM','4-PPM','8-PPM','16-PPM', ...
    'DCO-OFDM（4-QAM）','DCO-OFDM（16-QAM）'},{'OOK','4-PAM','8-PAM','2-PPM','4-PPM','8-PPM', ...
    '16-PPM','DCO-OFDM','DCO-OFDM-16QAM'},C);
choice(g1,2,'纠错编码','fec',{'未编码','RS(255,223)','Turbo 1/3','DVB-S2 LDPC 1/2'}, ...
    {'None','RS','Turbo','LDPC'},C);
number(g1,3,'净信息速率 (Mb/s)','bit_rate',1e6,C);
choice(g1,4,'OFDM 子载波点数','ofdm_fft',{'16','32','64','128','256','512','1024'}, ...
    [16 32 64 128 256 512 1024],C);
cp_field = number(g1,5,'OFDM 循环前缀（采样）','ofdm_cp',1,C);
cp_field.Limits = [0 1024]; cp_field.RoundFractionalValues = 'on';
bias_field = number(g1,6,'OFDM 直流偏置 (σ)','ofdm_bias_sigma',1,C);
bias_field.Limits = [1 6];
link_readout = uilabel(g1,'FontColor',C.mute,'FontSize',12,'Tag','uwld_link_readout', ...
    'WordWrap','on','Tooltip',['线路速率 = 净速率 ÷ 码率；采样率 = 线路速率 × 调制方式每比特的采样数。' ...
    '判决噪声与噪声带宽按净速率下的未编码 OOK 填写，回放时按采样率折算。']);
link_readout.Layout.Row = 7; link_readout.Layout.Column = [1 2];
g3 = form(comm_left,'光电转换',4,C);
setup_R = number(g3,1,'响应度 (A/W)','responsivity_a_w',1,C);
setup_eta = number(g3,2,'耦合效率','coupling',1,C);
setup_R.Limits = [0.01 2];
setup_eta.Limits = [0.01 1];
setup_R.ValueChangedFcn = @update_analysis_receiver;
setup_eta.ValueChangedFcn = @update_analysis_receiver;
number(g3,3,'OOK 每比特采样数','samples_per_bit',1,C);
number(g3,4,'OOK 每帧导频比特数','pilot_bits',1,C);
g2 = form(comm_right,'判决噪声',8,C);
g2.Parent.Layout.Row = 1;
choice(g2,1,'噪声模型','noise_model',{'等效高斯 RMS','物理噪声'},{'equivalent','physical'},C);
fields.noise_model.widget.ValueChangedFcn = @update_analysis_receiver;
setup_noise = number(g2,2,'噪声 RMS (µA)','decision_noise_rms_a',1e-6,C);
setup_noise.Limits = [1e-9 1e9];
setup_noise.ValueChangedFcn = @update_analysis_receiver;
number(g2,3,'噪声带宽 (MHz)','noise_bandwidth_hz',1e6,C);
number(g2,4,'热噪声密度 (pA/√Hz)','thermal_density_a_sqrt_hz',1e-12,C);
number(g2,5,'背景光功率 (µW)','background_power_w',1e-6,C);
number(g2,6,'暗电流 (nA)','dark_current_a',1e-9,C);
number(g2,7,'APD 增益','apd_gain',1,C);
number(g2,8,'APD 过量噪声因子','apd_excess_factor',1,C);

% 数值与运行
numeric_views = uitabgroup(page_content(advanced));
wave_tab = uitab(numeric_views,'Title','波动采样');
scatter_tab = uitab(numeric_views,'Title','蒙特卡洛');
run_tab = uitab(numeric_views,'Title','运行与复现');
g = sheet(wave_tab,5);
g1 = form(g,'网格与帧',5,C);
number(g1,1,'计算窗口 (mm)','window_m',1e-3,C);
number(g1,2,'网格点数（每边）','grid',1,C);
number(g1,3,'帧数','frames',1,C);
number(g1,4,'帧率 (帧/s)','fps',1,C);
sampling_readout = uilabel(g1,'FontColor',C.mute,'FontSize',12,'Tag','uwld_sampling_readout');
sampling_readout.Layout.Row = 5; sampling_readout.Layout.Column = [1 2];
for sampling_key = ["window_m","grid","frames","fps"]
    fields.(sampling_key).widget.ValueChangedFcn = @(~,~) update_sampling();
end
g2 = form(g,'相位屏',4,C);
choice(g2,1,'相位屏层数','layers',{'20','40','80','160'},[20 40 80 160],C);
choice(g2,2,'低频子谐波','subharmonic_levels',{'0 级','3 级','6 级'},[0 3 6],C);
choice(g2,3,'谱格采样','spectral_cell_sampling', ...
    {'中心值','面积平均'},{'center','area'},C);
note(g2,4,'3 级和 6 级子谐波需要 160 层。',C);

g = sheet(scatter_tab,3);
g1 = form(g,'光子包与种子',3,C);
number(g1,1,'散射起始种子','mc_seed',1,C);
number(g1,2,'散射种子数','mc_count',1,C);
number(g1,3,'每个种子的光子包数','packets',1,C);
g2 = form(g,'光晕估计（NEE）',2,C);
check(g2,1,'混合 NEE','nee',C);
number(g2,2,'每次碰撞的方向数','directions',1,C);

g = sheet(run_tab,4);
g1 = form(g,'运行方式',4,C);
choice(g1,1,'计算模式','mode',{'物理仿真','解析预览'},{'physics','preview'},C);
number(g1,2,'波动起始种子','wave_seed',1,C);
number(g1,3,'波动种子数','wave_count',1,C);
label_at(g1,4,'强制重算（不用缓存）');
force = uicheckbox(g1,'Text','启用','Tag','uwld_force','FontColor',C.text,'FontSize',13,'Value',false);
force.Layout.Row = 4; force.Layout.Column = 2;
register_help(force,'force','强制重算（不用缓存）');
g2 = form(g,'对照与参数文件',3,C);
label_at(g2,1,'0 / 3 / 6 级子谐波对照');
compare_btn = uibutton(g2,'Text','运行对照','Tag','uwld_compare', ...
    'ButtonPushedFcn',@(~,~) simulate(true));
compare_btn.Layout.Row = 1; compare_btn.Layout.Column = 2;
register_help(compare_btn,'compare','0 / 3 / 6 级子谐波对照');
label_at(g2,2,'当前参数');
save_cfg_btn = uibutton(g2,'Text','保存为 JSON','ButtonPushedFcn',@save_config);
save_cfg_btn.Layout.Row = 2; save_cfg_btn.Layout.Column = 2;
label_at(g2,3,'已载入的参数表');
clear_profiles = uibutton(g2,'Text','全部清除','ButtonPushedFcn',@reset_profiles);
clear_profiles.Layout.Row=3; clear_profiles.Layout.Column=2;
style_secondary([compare_btn save_cfg_btn clear_profiles]);

% 参数说明
guide_layout = uigridlayout(guide,[5 1],'RowHeight',{36,'1x',28,76,104}, ...
    'Padding',[14 12 14 12],'RowSpacing',7,'BackgroundColor',C.panel);
guide_bar = uigridlayout(guide_layout,[1 2],'ColumnWidth',{168,'1x'}, ...
    'Padding',[0 0 0 0],'BackgroundColor',C.panel);
guide_groups = unique(parameter_help.group,'stable');
guide_group = uidropdown(guide_bar,'Items',cellstr(guide_groups),'Tag','uwld_guide_category', ...
    'BackgroundColor',C.white,'FontColor',C.text,'ValueChangedFcn',@refresh_guide);
uilabel(guide_bar,'Text','点击参数行，在表格下方查看说明、计算公式和符号含义。','FontColor',C.mute);
guide_table = uitable(guide_layout,'Tag','uwld_guide_parameters','RowName',{}, ...
    'ColumnName',{'参数','当前设置','影响什么'},'ColumnWidth',{200,130,'1x'}, ...
    'CellSelectionCallback',@select_guide_row,'BackgroundColor',[C.white; C.panel]);
guide_heading = uilabel(guide_layout,'Tag','uwld_guide_heading','FontColor',C.text,'FontWeight','bold');
guide_detail = uitextarea(guide_layout,'Tag','uwld_guide_detail','Editable','off', ...
    'BackgroundColor',C.white,'FontColor',C.text);
guide_formula_card = uigridlayout(guide_layout,[3 1],'RowHeight',{18,37,'1x'}, ...
    'Padding',[10 6 10 6],'RowSpacing',2,'BackgroundColor',C.white);
uilabel(guide_formula_card,'Text','计算公式','FontWeight','bold','FontColor',C.accent);
guide_formula = uilabel(guide_formula_card,'Tag','uwld_guide_formula','Interpreter','latex', ...
    'FontSize',17,'FontColor',C.text);
guide_symbols = uilabel(guide_formula_card,'Tag','uwld_guide_symbols','WordWrap','on', ...
    'VerticalAlignment','top','FontColor',C.mute);

% ════════════════════════════════════════════════════════════
%  仿真结果（保留原有逻辑，视觉更新）
% ════════════════════════════════════════════════════════════
result_area = page_content(out);
result_views = uitabgroup(result_area,'Tag','uwld_result_views');
overview = uitab(result_views,'Title','光斑与功率','Tag','uwld_result_overview');
receiver = uitab(result_views,'Title','接收波形回放','Tag','uwld_result_receiver');
link_tab = uitab(result_views,'Title','跟踪与误码对照','Tag','uwld_link_tab');
set_link_runs = uwld_link_panel(link_tab);

overview_layout = page_content(overview);
overview_hint = uilabel(overview_layout,'Text','运行仿真或载入结果后查看光斑和功率。', ...
    'FontSize',15,'FontColor',C.mute,'HorizontalAlignment','center','WordWrap','on');
overview_hint.Layout.Row = 1; overview_hint.Layout.Column = 1;
results = uigridlayout(overview_layout,[6 2], ...
    'RowHeight',{42,32,'1.3x',22,'1x',124}, ...
    'ColumnWidth',{'1x','1x'},'Padding',[12 10 12 10], ...
    'RowSpacing',7,'ColumnSpacing',14,'BackgroundColor',C.panel,'Visible','off');
results.Layout.Row = 1; results.Layout.Column = 1;

result_controls = uigridlayout(results,[1 8], ...
    'ColumnWidth',{'1x',46,78,61,100,38,78,78},'Padding',[12 6 10 6], ...
    'BackgroundColor',C.white);
result_controls.Layout.Column = [1 2];

result_source = uilabel(result_controls,'Text','运行仿真或载入结果后可查看', ...
    'FontColor',C.accent,'FontWeight','bold','Tag','uwld_result_source');
uilabel(result_controls,'Text','子谐波','FontColor',C.mute);
mode_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_level','ValueChangedFcn',@change_result);
uilabel(result_controls,'Text','波动种子','FontColor',C.mute);
seed_result = uidropdown(result_controls,'Items',{'—'},'Enable','off', ...
    'Tag','uwld_result_seed','ValueChangedFcn',@change_frame);
uilabel(result_controls,'Text','帧','FontColor',C.mute,'HorizontalAlignment','right');
frame_result = uispinner(result_controls,'Limits',[1 Inf],'RoundFractionalValues','on', ...
    'Enable','off','Tag','uwld_result_frame','ValueChangedFcn',@select_frame);
play_timer = [];
window.DeleteFcn = @delete_playback;
play_button = uibutton(result_controls,'Text','▶ 播放','Enable','off', ...
    'Tag','uwld_result_play','ButtonPushedFcn',@play_frames, ...
    'BackgroundColor',C.white,'FontColor',C.text);

sel = uigridlayout(results,[1 4],'ColumnWidth',{108,112,88,106},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
component = uidropdown(sel,'Items',{'联合光斑','动态弹道','散射均值','散射标准误'}, ...
    'ValueChangedFcn',@change_frame,'Tag','uwld_component');
spot_view = uidropdown(sel,'Items',{'二维光斑','三维光强'},'ItemsData',{'2d','3d'}, ...
    'Value','2d','ValueChangedFcn',@change_frame,'Tag','uwld_spot_view');
scale = uidropdown(sel,'Items',{'线性色标','对数色标'},'ValueChangedFcn',@change_frame, ...
    'Tag','uwld_spot_scale');
uibutton(sel,'Text','保存光斑图','ButtonPushedFcn',@save_image, ...
    'BackgroundColor',C.white,'FontColor',C.text);

opts = uigridlayout(results,[1 4],'ColumnWidth',{65,78,100,'1x'},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
uilabel(opts,'Text','相机曝光','FontColor',C.mute);
dose = uidropdown(opts,'Items',{'高','中','低'},'ItemsData',{'high','medium','low'}, ...
    'Enable','off','Value','medium','Tag','uwld_camera_dose','ValueChangedFcn',@change_frame);
camera_noise = uicheckbox(opts,'Text','相机噪声','Value',true,'Enable','off', ...
    'Tag','uwld_camera_noise','ValueChangedFcn',@change_frame,'FontColor',C.text);

image_ax = chart(results,'uwld_spot_axes',3,1);
camera_ax = chart(results,'uwld_camera_axes',3,2);
frame_readout = uilabel(results,'Tag','uwld_result_time','FontColor',C.mute);
frame_readout.Layout.Row = 4; frame_readout.Layout.Column = 1;
location_view = uilabel(results,'Tag','uwld_camera_readout','FontColor',C.mute);
location_view.Layout.Row = 4; location_view.Layout.Column = 2;
power_ax = chart(results,'uwld_power_axes',5,1);
center_ax = chart(results,'uwld_center_axes',5,2);
power_summary = metric_table(results,1,'孔径接收功率', ...
    {'孔径半径','平均 (µW)','标准差 (µW)','闪烁指数'},'uwld_power_stats');
motion_summary = metric_card(results,2,'光斑与计算');

% ════════════════════════════════════════════════════════════
%  多场景链路预算标签页
% ════════════════════════════════════════════════════════════
scan_root = uigridlayout(scan_tab,[1 2],'ColumnWidth',{312,'1x'},'Padding',[12 10 12 10], ...
    'BackgroundColor',C.panel,'ColumnSpacing',12);

% 左：参数面板
scan_param_panel = uipanel(scan_root,'Title','扫描参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.white,'ForegroundColor',C.text,'BorderType','line');
scan_params = uigridlayout(scan_param_panel,[14 2],'ColumnWidth',{'1x',112}, ...
    'RowHeight',repmat({28},1,14),'Padding',[10 8 10 8],'BackgroundColor',C.white);

scan_lbl = @(r,t) place_label(scan_params,r,t,C);
scan_lbl(1,'距离范围：从 (m)');
scan_dist_min = uieditfield(scan_params,'numeric','Value',1,'Limits',[0.1 100]);
scan_dist_min.Layout.Row=1; scan_dist_min.Layout.Column=2;

scan_lbl(2,'距离范围：到 (m)');
scan_dist_max = uieditfield(scan_params,'numeric','Value',15,'Limits',[1 500]);
scan_dist_max.Layout.Row=2; scan_dist_max.Layout.Column=2;

scan_lbl(3,'“1”电平发射功率 1 (mW)');
scan_p1 = uieditfield(scan_params,'numeric','Value',1,'Limits',[0.001 1e6]);
scan_p1.Layout.Row=3; scan_p1.Layout.Column=2;

scan_lbl(4,'“1”电平发射功率 2 (mW)');
scan_p2 = uieditfield(scan_params,'numeric','Value',10,'Limits',[0 1e6]);
scan_p2.Layout.Row=4; scan_p2.Layout.Column=2;

scan_lbl(5,'“1”电平发射功率 3 (mW)');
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
scan_noise = uieditfield(scan_params,'numeric','Value',defaults.decision_noise_rms_a*1e6, ...
    'Limits',setup_noise.Limits,'Tag','uwld_scan_noise');
scan_noise.Layout.Row=10; scan_noise.Layout.Column=2;

scan_lbl(11,'束腰半径 (mm)');
scan_w0 = uieditfield(scan_params,'numeric','Value',0.8,'Limits',[0.01 100]);
scan_w0.Layout.Row=11; scan_w0.Layout.Column=2;

scan_lbl(12,'未编码 BER 参考线');
scan_fec = uieditfield(scan_params,'numeric','Value',3.8e-3,'Limits',[1e-15 0.5],'ValueDisplayFormat','%.2e');
scan_fec.Layout.Row=12; scan_fec.Layout.Column=2;

scan_run_btn = uibutton(scan_params,'Text','▶ 运行多场景扫描', ...
    'BackgroundColor',C.accent,'FontColor',C.white,'FontWeight','bold');
scan_run_btn.Layout.Row=13; scan_run_btn.Layout.Column=[1 2];
scan_run_btn.ButtonPushedFcn = @run_scan;

scan_save_btn = uibutton(scan_params,'Text','导出扫描图', ...
    'BackgroundColor',C.white,'FontColor',C.text,'Enable','off');
scan_save_btn.Layout.Row=14; scan_save_btn.Layout.Column=[1 2];
scan_save_btn.ButtonPushedFcn = @save_scan;

% 右：结果视图
scan_right = uigridlayout(scan_root,[3 1],'RowHeight',{28,'1x',68}, ...
    'BackgroundColor',C.panel);
scan_status_lbl = uilabel(scan_right,'Text','请设置参数后运行扫描', ...
    'FontColor',C.accent,'FontWeight','bold');
scan_status_lbl.Layout.Row=1;

scan_fig_tabs = uitabgroup(scan_right);
scan_fig_tabs.Layout.Row=2;
scan_ber_tab_view  = uitab(scan_fig_tabs,'Title','BER vs 距离');
scan_pwr_tab_view  = uitab(scan_fig_tabs,'Title','最低发射功率');
scan_tbl_tab_view  = uitab(scan_fig_tabs,'Title','最大链路距离');

scan_ber_ax = chart(data_page(scan_ber_tab_view),'',1,1);
scan_pwr_ax = chart(data_page(scan_pwr_tab_view),'',1,1);
scan_tbl = uitable(data_page(scan_tbl_tab_view), ...
    'ColumnName',{'水体','孔径(mm)','最大距离(m)','消光系数(m⁻¹)'}, ...
    'RowName',{},'ColumnWidth',{150,80,100,120},'Tag','uwld_scan_table');
scan_tbl.BackgroundColor = [C.bg; C.white];
addStyle(scan_tbl,uistyle('FontColor',C.text));

scan_range_lbl = uilabel(scan_right,'Text','', ...
    'FontColor',C.mute,'WordWrap','on','FontSize',11);
scan_range_lbl.Layout.Row=3;
scan_result = [];

% ════════════════════════════════════════════════════════════
%  BER 降低方案对比
% ════════════════════════════════════════════════════════════
ber_root = uigridlayout(ber_tab,[1 2],'ColumnWidth',{312,'1x'}, ...
    'Padding',[12 10 12 10],'BackgroundColor',C.panel,'ColumnSpacing',12);

ber_param_panel = uipanel(ber_root,'Title','接收参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.white,'ForegroundColor',C.text);
ber_params = uigridlayout(ber_param_panel,[8 2],'ColumnWidth',{'1x',112}, ...
    'RowHeight',{28,28,28,28,28,34,30,30},'Padding',[10 8 10 8],'BackgroundColor',C.white);

bl = @(r,t) place_label(ber_params,r,t,C);
bl(1,'“1”电平接收功率 (µW)');
ber_P = uieditfield(ber_params,'numeric','Value',4.1,'Limits',[1e-9 1e9],'Tag','uwld_ber_on_power', ...
    'Tooltip',['初值 4.1 µW 约为 10 m 归档中“1”电平的峰值。' ...
    '等概率 OOK、“0”电平功率为零时，比特平均功率是它的一半。']);
ber_P.Layout.Row=1; ber_P.Layout.Column=2;

bl(2,'噪声 RMS (µA)');
ber_sigma = uieditfield(ber_params,'numeric','Value',defaults.decision_noise_rms_a*1e6, ...
    'Limits',setup_noise.Limits,'Tag','uwld_ber_sigma');
ber_sigma.Layout.Row=2; ber_sigma.Layout.Column=2;

bl(3,'响应度 (A/W)');
ber_R = uieditfield(ber_params,'numeric','Value',0.30,'Limits',[1e-3 5]);
ber_R.Layout.Row=3; ber_R.Layout.Column=2;

bl(4,'耦合效率');
ber_eta = uieditfield(ber_params,'numeric','Value',0.80,'Limits',[1e-4 1]);
ber_eta.Layout.Row=4; ber_eta.Layout.Column=2;

ber_model = uilabel(ber_params,'Text','噪声模型：等效高斯噪声','FontColor',C.mute);
ber_model.Layout.Row=5; ber_model.Layout.Column=[1 2];

ber_run_btn = uibutton(ber_params,'Text','▶ 计算所有方案', ...
    'BackgroundColor',C.accent,'FontColor',C.white,'FontWeight','bold', ...
    'Tooltip',['“轴上孔径”一项使用当前案例所选种子的逐帧光场，' ...
    '只在计算窗口能完整容纳该圆孔时计算。']);
ber_run_btn.Layout.Row=6; ber_run_btn.Layout.Column=[1 2];
ber_run_btn.ButtonPushedFcn = @run_ber_compare;

ber_power_scan_btn = uibutton(ber_params,'Text','功率-BER 曲线扫描', ...
    'BackgroundColor',C.white,'FontColor',C.accent);
ber_power_scan_btn.Layout.Row=7; ber_power_scan_btn.Layout.Column=[1 2];
ber_power_scan_btn.ButtonPushedFcn = @run_ber_power_scan;

ber_cal_btn = uibutton(ber_params,'Text','载入标定参数','Tooltip','读取 参数/uwld_calibration.json', ...
    'BackgroundColor',C.white,'FontColor',C.accent,'Tag','uwld_ber_calibration');
ber_cal_btn.Layout.Row=8; ber_cal_btn.Layout.Column=[1 2];
ber_cal_btn.ButtonPushedFcn = @load_ber_calibration;

ber_right = uigridlayout(ber_root,[2 1],'RowHeight',{'1x',232},'BackgroundColor',C.panel);
ber_ax = chart(ber_right,'',1,1);
ber_table = uitable(ber_right,'ColumnName',{'方案','BER','结果依据'}, ...
    'RowName',{},'ColumnWidth',{'12x','5x','16x'},'Tag','uwld_ber_results');
ber_table.Layout.Row=2;
ber_table.BackgroundColor = [C.bg; C.white];
addStyle(ber_table,uistyle('FontColor',C.text));
ber_reference = 3.8e-3;

% ════════════════════════════════════════════════════════════
%  湍流统计分析
% ════════════════════════════════════════════════════════════
turb_root = uigridlayout(turb_tab,[1 2],'ColumnWidth',{312,'1x'}, ...
    'Padding',[12 10 12 10],'BackgroundColor',C.panel,'ColumnSpacing',12);

turb_param_panel = uipanel(turb_root,'Title','平面波参考参数','FontWeight','bold','FontSize',14, ...
    'BackgroundColor',C.white,'ForegroundColor',C.text);
turb_params_grid = uigridlayout(turb_param_panel,[14 2],'ColumnWidth',{'1x',112}, ...
    'RowHeight',repmat({28},1,14),'Padding',[10 8 10 8],'BackgroundColor',C.white);

tl = @(r,t) place_label(turb_params_grid,r,t,C);
tl(1,'传播距离 (m)');
t_dist = uieditfield(turb_params_grid,'numeric','Value',5,'Limits',[0.01 1000]);
t_dist.Layout.Row=1; t_dist.Layout.Column=2;

tl(2,'波长 (nm)');
t_lam = uieditfield(turb_params_grid,'numeric','Value',532,'Limits',[200 2000]);
t_lam.Layout.Row=2; t_lam.Layout.Column=2;

tl(3,'水体折射率');
t_n = uieditfield(turb_params_grid,'numeric','Value',1.333,'Limits',[1 2]);
t_n.Layout.Row=3; t_n.Layout.Column=2;

tl(4,'温度耗散率 χₜ (K²/s)');
t_chi = uieditfield(turb_params_grid,'numeric','Value',4e-6,'Limits',[0 1], ...
    'ValueDisplayFormat','%.2e');
t_chi.Layout.Row=4; t_chi.Layout.Column=2;

tl(5,'动能耗散率 ε (m²/s³)');
t_eps = uieditfield(turb_params_grid,'numeric','Value',1e-6,'Limits',[1e-12 1], ...
    'ValueDisplayFormat','%.2e');
t_eps.Layout.Row=5; t_eps.Layout.Column=2;

tl(6,'温盐参数 ω');
t_omega = uieditfield(turb_params_grid,'numeric','Value',-3,'Limits',[-5 -0.0001], ...
    'Tooltip','温盐比 ω：−5 温度主导，趋近 0 盐度主导（Nikishov 谱适用范围 [−5, 0)）');
t_omega.Layout.Row=6; t_omega.Layout.Column=2;

tl(7,'接收孔径半径 (mm)');
t_ap = uieditfield(turb_params_grid,'numeric','Value',3,'Limits',[0.01 500]);
t_ap.Layout.Row=7; t_ap.Layout.Column=2;

tl(8,'“1”电平接收功率 (µW)');
t_P = uieditfield(turb_params_grid,'numeric','Value',4.1,'Limits',[1e-9 1e9], ...
    'Tag','uwld_turb_on_power','Tooltip','输入时间平均的“1”电平。比特等概且关断功率为零时，比特平均功率为其一半。');
t_P.Layout.Row=8; t_P.Layout.Column=2;

tl(9,'噪声 RMS (µA)');
t_sig = uieditfield(turb_params_grid,'numeric','Value',defaults.decision_noise_rms_a*1e6, ...
    'Limits',setup_noise.Limits,'Tag','uwld_t_sig');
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
    'BackgroundColor',C.accent,'FontColor',C.white,'FontWeight','bold');
turb_run_btn.Layout.Row=13; turb_run_btn.Layout.Column=[1 2];
turb_run_btn.ButtonPushedFcn = @run_turb_stats;
turb_sync = uibutton(turb_params_grid,'Text','读取当前信道与接收参数', ...
    'ButtonPushedFcn',@sync_turbulence_inputs,'Tag','uwld_turb_sync');
turb_sync.Layout.Row=14; turb_sync.Layout.Column=[1 2];

turb_right = uigridlayout(turb_root,[3 1],'RowHeight',{28,'1x',188},'BackgroundColor',C.panel);
turb_status_lbl = uilabel(turb_right,'Text','请输入参数后计算','FontColor',C.accent,'FontWeight','bold');
turb_status_lbl.Layout.Row=1;

turb_view_tabs = uitabgroup(turb_right);
turb_view_tabs.Layout.Row=2;
turb_pdf_tab = uitab(turb_view_tabs,'Title','衰落概率密度');
turb_ber_tab_v = uitab(turb_view_tabs,'Title','湍流 BER 分析');
turb_pdf_ax = chart(data_page(turb_pdf_tab),'',1,1);
turb_ber_ax = chart(data_page(turb_ber_tab_v),'',1,1);

turb_summary = uitextarea(turb_right,'Editable','off','FontSize',12, ...
    'BackgroundColor',C.white,'FontColor',C.text);
turb_summary.Layout.Row=3;

malaga_layout = uigridlayout(malaga_tab,[3 2], ...
    'ColumnWidth',{'1x','1x'},'RowHeight',{64,'1x',110}, ...
    'Padding',[14 10 14 10],'BackgroundColor',C.panel);
malaga_controls = uigridlayout(malaga_layout,[2 5], ...
    'ColumnWidth',{'1x','1x','1x',112,112},'RowHeight',{19,30},'Padding',[0 0 0 0], ...
    'BackgroundColor',C.panel);
malaga_controls.Layout.Column = [1 2];
for label = ["结果工况","波动种子","固定圆孔半径"]
    uilabel(malaga_controls,'Text',label,'FontColor',C.text);
end
malaga_case = uidropdown(malaga_controls,'Items',{'—'},'Tag','uwld_malaga_case', ...
    'Enable','off','ValueChangedFcn',@select_malaga_case);
malaga_case.Layout.Row=2; malaga_case.Layout.Column=1;
malaga_seed = uidropdown(malaga_controls,'Items',{'—'},'Tag','uwld_malaga_seed', ...
    'Enable','off','ValueChangedFcn',@clear_malaga);
malaga_seed.Layout.Row=2; malaga_seed.Layout.Column=2;
malaga_radius = uidropdown(malaga_controls,'Items',{'—'},'Tag','uwld_malaga_radius', ...
    'Enable','off','ValueChangedFcn',@clear_malaga);
malaga_radius.Layout.Row=2; malaga_radius.Layout.Column=3;
malaga_button = uibutton(malaga_controls,'Text','拟合 Málaga','Tag','uwld_fit_malaga', ...
    'Enable','off','BackgroundColor',C.accent,'FontColor',C.white, ...
    'ButtonPushedFcn',@run_malaga);
malaga_button.Layout.Row=2; malaga_button.Layout.Column=4;
malaga_interval = uibutton(malaga_controls,'Text','参数区间','Enable','off', ...
    'ButtonPushedFcn',@run_malaga_interval);
malaga_interval.Layout.Row=2; malaga_interval.Layout.Column=5;
malaga_pdf = chart(malaga_layout,'uwld_malaga_pdf',2,1);
malaga_cdf = chart(malaga_layout,'uwld_malaga_cdf',2,2);
malaga_summary = uitextarea(malaga_layout,'Editable','off','Tag','uwld_malaga_summary', ...
    'BackgroundColor',C.white,'FontColor',C.text, ...
    'Value',{'运行仿真或载入案例后，选择一个种子和孔径。'});
malaga_summary.Layout.Row=3; malaga_summary.Layout.Column=[1 2];
uwld_research_panel(experiments_tab,@research_state,@collect);

% ════════════════════════════════════════════════════════════
%  仿真设置底部工具栏
% ════════════════════════════════════════════════════════════
action_bar = uigridlayout(setup_layout,[1 5], ...
    'ColumnWidth',{100,100,'1x',66,120}, ...
    'Padding',[2 12 2 12],'ColumnSpacing',9,'BackgroundColor',C.bg);
action_bar.Layout.Row = 2;

import_btn = uibutton(action_bar,'Text','载入结果', ...
    'BackgroundColor',C.white,'FontColor',C.text,'ButtonPushedFcn',@load_result);
save_btn = uibutton(action_bar,'Text','导出结果','Enable','off', ...
    'BackgroundColor',C.white,'FontColor',C.text,'ButtonPushedFcn',@save_result);
status = uilabel(action_bar,'Text','就绪','FontColor',C.mute, ...
    'HorizontalAlignment','right','Tooltip','就绪','Tag','uwld_status');
stop_btn = uibutton(action_bar,'Text','停止','Enable','off', ...
    'BackgroundColor',C.white,'FontColor',C.err,'ButtonPushedFcn',@request_stop);
start_btn = uibutton(action_bar,'Text','运行仿真','FontWeight','bold', ...
    'BackgroundColor',C.accent,'FontColor',C.white, ...
    'Tag','uwld_start','ButtonPushedFcn',@(~,~) simulate(false));

result_views.SelectionChangedFcn = @switch_view;
setup_views.SelectionChangedFcn = @select_setup_view;
analysis_views.SelectionChangedFcn = @repaint;
scan_fig_tabs.SelectionChangedFcn = @repaint;
turb_view_tabs.SelectionChangedFcn = @repaint;
for tab_group = [setup_views channel_views numeric_views analysis_views result_views scan_fig_tabs turb_view_tabs]
    set(tab_group.Children,'BackgroundColor',C.panel);
end
for dependent_key = ["velocity_mode","dual","nee","modulation","fec","bit_rate","ofdm_fft", ...
        "ofdm_cp","ofdm_bias_sigma"]
    fields.(dependent_key).widget.ValueChangedFcn = @(~,~) update_dependent();
end
update_sampling();
update_dependent();
set(findall(window,'-property','FontName'),'FontName',C.font);
update_analysis_receiver();
refresh_guide();
open_page(1);
window.Visible = visibility;
repaint();

% ════════════════════════════════════════════════════════════
%  局部函数
% ════════════════════════════════════════════════════════════

    function open_page(index)
        active_page = index;
        set(pages,'Visible','off');
        pages(index).Visible = 'on';
        set(nav,'BackgroundColor',C.navy,'FontColor',C.nav_text,'FontWeight','normal');
        set(nav(index),'BackgroundColor',C.nav_active,'FontColor',C.white,'FontWeight','bold');
        page_title.Text = page_names(index);
        reset_btn_head.Visible = matlab.lang.OnOffSwitchState(index==1);
        switch_view();
    end

    function layout = page_content(parent)
        layout = uigridlayout(parent,[1 1],'Padding',[0 0 0 0],'BackgroundColor',C.panel);
    end

    function ax = chart(parent,tag,row,column)
        tile = uipanel(parent,'BorderType','none','BackgroundColor',C.white);
        tile.Layout.Row = row; tile.Layout.Column = column;
        inner = uigridlayout(tile,[1 1],'Padding',[8 5 8 3],'BackgroundColor',C.white);
        ax = uiaxes(inner,'Tag',tag,'Color',C.white,'XColor',C.mute,'YColor',C.mute, ...
            'GridColor',C.mute,'GridAlpha',0.18,'ColorOrder',C.series,'FontSize',11);
    end

    function value = metric_card(parent,column,heading)
        card = uigridlayout(parent,[2 1],'RowHeight',{20,'1x'}, ...
            'Padding',[14 8 14 8],'RowSpacing',4,'BackgroundColor',C.white);
        card.Layout.Row = 6; card.Layout.Column = column;
        uilabel(card,'Text',heading,'FontWeight','bold','FontColor',C.text);
        value = uilabel(card,'FontSize',12,'FontColor',C.text, ...
            'WordWrap','on','VerticalAlignment','top','Interpreter','none');
    end

    function value = metric_table(parent,column,heading,columns,tag)
        card = uigridlayout(parent,[2 1],'RowHeight',{20,'1x'}, ...
            'Padding',[14 8 14 6],'RowSpacing',4,'BackgroundColor',C.white);
        card.Layout.Row = 6; card.Layout.Column = column;
        uilabel(card,'Text',heading,'FontWeight','bold','FontColor',C.text);
        value = uitable(card,'ColumnName',columns,'RowName',{},'Tag',tag, ...
            'ColumnWidth',repmat({'1x'},1,numel(columns)),'FontSize',12, ...
            'BackgroundColor',[C.white; C.panel],'RowStriping','off');
    end

    function layout = data_page(parent)
        layout = uigridlayout(parent,[1 1],'Padding',[8 6 8 6],'BackgroundColor',C.panel);
    end

    function switch_view(varargin)
        select_result_view();
        repaint();
    end

    function repaint(varargin)
        drawnow nocallbacks
    end

    function layout = sheet(parent,rows)
        % 两列卡片，行高按两张卡片中较多的行数给出。
        layout = uigridlayout(parent,[2 2], ...
            'RowHeight',{64+40*rows,'1x'},'ColumnWidth',{'1x','1x'}, ...
            'Padding',[16 16 16 12],'ColumnSpacing',18,'Scrollable','on', ...
            'BackgroundColor',C.panel);
    end

    function inner = form(parent,title_str,rows,Ci)
        % 左侧参数名，右侧固定宽度的输入框。
        panel = uipanel(parent,'Title',title_str,'FontWeight','bold','FontSize',14, ...
            'BackgroundColor',Ci.white,'ForegroundColor',Ci.text,'BorderType','none');
        inner = uigridlayout(panel,[rows+1,2], ...
            'ColumnWidth',{'1x',180},'RowSpacing',10,'ColumnSpacing',16, ...
            'RowHeight',[repmat({30},1,rows),{'1x'}], ...
            'Padding',[18 14 18 10],'BackgroundColor',Ci.white);
    end

    function w = label_at(parent,row,title_str)
        w = uilabel(parent,'Text',title_str,'FontColor',C.text,'FontSize',13);
        w.Layout.Row = row; w.Layout.Column = 1;
    end

    function note(parent,row,title_str,Ci)
        w = uilabel(parent,'Text',title_str,'FontColor',Ci.mute,'FontSize',12,'WordWrap','on');
        w.Layout.Row = row; w.Layout.Column = [1 2];
    end

    function style_secondary(buttons)
        set(buttons,'BackgroundColor',C.white,'FontColor',C.accent,'FontSize',13);
    end

    function w = number(parent,row,title_str,key,sc,Ci)
        label_at(parent,row,title_str);
        w = uieditfield(parent,'numeric','Value',defaults.(key)/sc, ...
            'ValueDisplayFormat','%.9g','FontSize',13, ...
            'BackgroundColor',Ci.input,'FontColor',Ci.text,'Tag',['uwld_param_' key]);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',sc,'numeric',true);
        register_help(w,key,title_str);
    end

    function choice(parent,row,title_str,key,items,values,Ci)
        label_at(parent,row,title_str);
        w = uidropdown(parent,'Items',items,'ItemsData',values,'Value',defaults.(key), ...
            'BackgroundColor',Ci.input,'FontColor',Ci.text,'FontSize',13,'Tag',['uwld_param_' key]);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
        register_help(w,key,title_str);
    end

    function check(parent,row,title_str,key,Ci)
        label_at(parent,row,title_str);
        w = uicheckbox(parent,'Value',defaults.(key),'Text','启用','FontColor',Ci.text, ...
            'FontSize',13,'Tag',['uwld_param_' key]);
        w.Layout.Row = row; w.Layout.Column = 2;
        fields.(key) = struct('widget',w,'scale',1,'numeric',false);
        register_help(w,key,title_str);
    end


    function register_help(widget,key,title_str)
        item = parameter_help(parameter_help.key==string(key),:);
        assert(size(item,1)==1,'缺少唯一的参数说明 %s。',key);
        parameter_labels.(key) = title_str;
        widget.Tooltip = item.effect + newline + item.detail;
    end

    function select_setup_view(varargin)
        if setup_views.SelectedTab==guide, refresh_guide(); end
        repaint();
    end

    function refresh_guide(varargin)
        list = parameter_help(parameter_help.group==string(guide_group.Value),:);
        values = strings(size(list,1),3);
        for j = 1:size(list,1)
            key = char(list.key(j));
            values(j,:) = [string(parameter_labels.(key)),parameter_value_text(key),list.effect(j)];
        end
        guide_table.Data = cellstr(values);
        guide_table.UserData = list;
        show_guide_row(1);
    end

    function select_guide_row(~,event)
        if ~isempty(event.Indices), show_guide_row(event.Indices(1,1)); end
    end

    function show_guide_row(j)
        list = guide_table.UserData;
        key = char(list.key(j));
        guide_heading.Text = string(parameter_labels.(key)) + " · " + parameter_value_text(key);
        guide_detail.Value = cellstr(list.detail(j));
        if list.latex(j) == ""
            guide_formula.Text = '';
            guide_symbols.Text = '';
            guide_formula_card.Visible = 'off';
            guide_layout.RowHeight = {36,'1x',28,108,0};
        else
            guide_formula.Text = "$" + list.latex(j) + "$";
            guide_symbols.Text = list.symbols(j);
            guide_formula_card.Visible = 'on';
            guide_layout.RowHeight = {36,'1x',28,76,104};
        end
    end

    function value = parameter_value_text(key)
        value = "操作";
        if isfield(fields,key)
            info = fields.(key);
            widget = info.widget;
            if info.numeric
                value = string(sprintf('%.9g',widget.Value));
                if strcmp(widget.Enable,'off'), value = value+"（未启用）"; end
            elseif islogical(widget.Value)
                value = on_off_text(widget.Value);
            else
                chosen = find(string(widget.ItemsData)==string(widget.Value),1);
                value = string(widget.Items{chosen});
            end
        elseif ismember(string(key),["pointing_series","phase_profile","particle_distribution","petzold_table"])
            value = "未载入";
            if isfield(extra_profiles,key)
                value = "已载入 " + size(extra_profiles.(key),1) + " 行";
            end
        elseif strcmp(key,'force')
            value = on_off_text(force.Value);
        elseif strcmp(key,'water_preset')
            value = "按需填入";
        end
    end

    function value = on_off_text(enabled)
        value = "关闭";
        if enabled, value = "启用"; end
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
        ks = fieldnames(extra_profiles);
        for i = 1:numel(ks), p.(ks{i}) = extra_profiles.(ks{i}); end
    end

    function profile_button(parent,row,caption,key)
        label_at(parent,row,caption);
        button = uibutton(parent,'Text','载入 CSV…','ButtonPushedFcn',@(~,~) load_profile(key), ...
            'Tag',['uwld_profile_' key]);
        style_secondary(button);
        button.Layout.Row=row; button.Layout.Column=2;
        profile_buttons.(key) = button;
        register_help(button,key,caption);
    end

    function load_profile(key)
        [name,folder] = uigetfile('*.csv','选择参数表');
        if isequal(name,0), return; end
        try
            data = readmatrix(fullfile(folder,name));
            validateattributes(data,{'numeric'},{'nonempty','real','finite','2d'});
            columns = struct('pointing_series',5,'phase_profile',3,'particle_distribution',2,'petzold_table',2);
            assert(size(data,2)==columns.(key),'参数表列数应为 %d。',columns.(key));
            extra_profiles.(key) = data;
            profile_buttons.(key).Text = sprintf('已载入 %d 行',size(data,1));
            set_status("已载入 "+string(name));
        catch err, show_error(err); end
    end

    function reset_profiles(varargin)
        extra_profiles = struct();
        reset_profile_buttons();
        set_status('已清除载入的参数表');
    end

    function reset_profile_buttons()
        for profile_key = string(fieldnames(profile_buttons)).'
            profile_buttons.(profile_key).Text = '载入 CSV…';
        end
    end

    function update_sampling()
        % 格距和序列时长随窗口、网格、帧数与帧率即时更新。
        window_mm = fields.window_m.widget.Value;
        points = fields.grid.widget.Value;
        sequence_s = (fields.frames.widget.Value-1)/fields.fps.widget.Value;
        sampling_readout.Text = sprintf('格距 %.3g mm · 序列时长 %.3g s',window_mm/points,sequence_s);
    end

    function update_dependent()
        % 只在相应开关打开时才用到的输入框随开关变灰。
        uniform_drift = strcmp(fields.velocity_mode.widget.Value,'uniform');
        set([fields.vx_m_s.widget fields.vy_m_s.widget],'Enable',matlab.lang.OnOffSwitchState(uniform_drift));
        fields.comparison_radius_m.widget.Enable = matlab.lang.OnOffSwitchState(fields.dual.widget.Value);
        fields.directions.widget.Enable = matlab.lang.OnOffSwitchState(fields.nee.widget.Value);
        is_ofdm = startsWith(string(fields.modulation.widget.Value),"DCO-OFDM");
        set([fields.ofdm_fft.widget fields.ofdm_cp.widget fields.ofdm_bias_sigma.widget], ...
            'Enable',matlab.lang.OnOffSwitchState(is_ofdm));
        % 循环前缀不能超过子载波点数：上限随点数变化，超出时先收到上限。
        cp_widget = fields.ofdm_cp.widget;
        fft_points = double(fields.ofdm_fft.widget.Value);
        cp_widget.Value = min(cp_widget.Value,fft_points);
        cp_widget.Limits = [0 fft_points];
        update_link_readout();
    end

    function update_link_readout()
        % 线路速率、采样率与噪声折算随调制、编码、净速率即时更新。
        try
            s = uwld_link_settings(collect());
            text = sprintf('线路速率 %.4g Mb/s · 采样率 %.4g MS/s · 噪声带宽为填写值的 %.3g 倍', ...
                s.line_rate_bps/1e6,s.sample_rate_hz/1e6,s.noise_bandwidth_ratio);
            link_readout.FontColor = C.mute;
        catch err
            text = err.message;
            link_readout.FontColor = C.err;
        end
        link_readout.Text = text;
    end

    function show_derived(varargin)
        try
            d = uwld_derived_channel(collect());
            message = sprintf(['接收面高斯束半径 %.3g mm，主孔径半径是它的 %.3g 倍\n' ...
                'Kolmogorov 微尺度 %.3g mm · 横截面轴比 %.3g · 谱强度倍数 %.3g\n' ...
                '各向同性平面波参考：Rytov 方差 %.3g · 孔径闪烁指数 %.3g · 相干半径 %.3g mm'], ...
                d.beam_radius_m*1e3,d.aperture_to_beam,d.kolmogorov_m*1e3,d.projected_ratio, ...
                d.normalized_psd_multiplier,d.reference_rytov,d.reference_scintillation, ...
                d.reference_coherence_m*1e3);
            uialert(window,message,'信道派生量','Icon','info');
        catch err, show_error(err); end
    end

    function state = research_state()
        state = struct('runs',{current},'run_index',mode_result.Value,'seed_index',seed_result.Value);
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
        update_sampling();
        update_dependent();
    end

    function apply_water_preset(control,~)
        if control.Value==0, return; end
        p = presets(control.Value);
        fields.absorption.widget.Value = p.absorption;
        fields.scattering.widget.Value = p.scattering;
        control.Value = 0;
        set_status(sprintf('已应用预设：%s  a=%.3f  b=%.3f', p.name, p.absorption, p.scattering));
    end

    function reset_config(~,~)
        extra_profiles = struct();
        reset_profile_buttons();
        fill(defaults);
        analysis_geometry = [];
        analysis_nu = defaults.nu;
        update_analysis_receiver();
        refresh_guide();
        set_status('已恢复初始参数。');
    end

    function update_analysis_receiver(varargin)
        scan_noise.Value = setup_noise.Value;
        ber_sigma.Value = setup_noise.Value;
        t_sig.Value = setup_noise.Value;
        scan_resp.Value = setup_R.Value;
        ber_R.Value = setup_R.Value;
        t_resp.Value = setup_R.Value;
        scan_coup.Value = setup_eta.Value;
        ber_eta.Value = setup_eta.Value;
        t_coup.Value = setup_eta.Value;
        use_legacy = strcmp(fields.noise_model.widget.Value,'equivalent');
        for field = [setup_noise,scan_noise,ber_sigma,t_sig]
            field.Enable = matlab.lang.OnOffSwitchState(use_legacy);
        end
        for key = ["noise_bandwidth_hz","thermal_density_a_sqrt_hz","background_power_w", ...
                "dark_current_a","apd_gain","apd_excess_factor"]
            fields.(key).widget.Enable = matlab.lang.OnOffSwitchState(~use_legacy);
        end
        if use_legacy
            ber_model.Text = '噪声模型：等效高斯噪声';
        else
            ber_model.Text = '噪声模型：物理噪声（参数取自接收设置）';
        end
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
        stop_playback();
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
            delete(window);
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
            opts_s.responsivity = scan_resp.Value;
            opts_s.coupling = scan_coup.Value;
            opts_s.sigma_n = scan_noise.Value * 1e-6;
            opts_s.fec_threshold = scan_fec.Value;
            p = collect();
            opts_s.receiver = p;
            opts_s.wavelength_m = p.wavelength_m;
            opts_s.water_index = p.water_index;
            scan_result = uwld_scenario_scan(opts_s);
            draw_scan_results();
            scan_save_btn.Enable = 'on';
            scan_status_lbl.Text = sprintf('扫描完成 · %d 种水质 × %d 孔径 × %d 个距离点 · %s', ...
                numel(scan_result.water),numel(scan_result.apertures_m),numel(scan_result.dist_m), ...
                scan_result.receiver.noise_label);
        catch err
            scan_status_lbl.Text = '扫描失败：' + string(err.message);
        end
        scan_run_btn.Enable = 'on';
        repaint();
    end

    function draw_scan_results()
        if isempty(scan_result), return; end
        R = scan_result;
        colors = lines(numel(R.water));
        d = R.dist_m;
        % BER vs 距离（第一个孔径，所有功率中最大的）
        cla(scan_ber_ax);
        hold(scan_ber_ax,'on');
        pi_max = R.max_power_index;
        for wi = 1:numel(R.water)
            ber_line = squeeze(R.ber(wi,1,:,pi_max));
            semilogy(scan_ber_ax, d, ber_line, ...
                'Color',colors(wi,:),'LineWidth',1.8, ...
                'DisplayName',R.water(wi).name);
        end
        yline(scan_ber_ax,R.fec_hard,'--',sprintf('参考线 %.2g',R.fec_hard), ...
            'Color',C.warn,'LineWidth',1.2,'HandleVisibility','off');
        hold(scan_ber_ax,'off');
        scan_ber_ax.YScale = 'log';
        xlabel(scan_ber_ax,'距离 (m)','Color',C.mute);
        ylabel(scan_ber_ax,'BER','Color',C.mute);
        title(scan_ber_ax,sprintf('BER vs 距离（孔径 %.2f mm，P_tx=%.0f mW）', ...
            R.aperture_mm(1), R.max_power_W*1e3),'Color',C.text);
        grid(scan_ber_ax,'on'); legend(scan_ber_ax,'Location','best','TextColor',C.text,'Color',C.white);

        % 最低发射功率
        cla(scan_pwr_ax);
        hold(scan_pwr_ax,'on');
        apertureIdx = R.largest_aperture_index;
        for wi = 1:numel(R.water)
            minPower = reshape(R.min_P_tx_W(wi,apertureIdx,:),1,[]);
            semilogy(scan_pwr_ax, d, minPower*1e3, ...
                'Color',colors(wi,:),'LineWidth',1.8,'DisplayName',R.water(wi).name);
        end
        hold(scan_pwr_ax,'off');
        xlabel(scan_pwr_ax,'距离 (m)','Color',C.mute);
        ylabel(scan_pwr_ax,'“1”电平发射功率 (mW)','Color',C.mute);
        title(scan_pwr_ax,sprintf('BER 参考功率 · %.2f mm 半径 · BER %.2g', ...
            R.aperture_mm(apertureIdx),R.fec_hard),'Color',C.text);
        grid(scan_pwr_ax,'on'); legend(scan_pwr_ax,'Location','best','TextColor',C.text,'Color',C.white);
        scan_pwr_ax.YScale = 'log';
        for power_mW = unique(R.P_tx_W(:).')*1e3
            yline(scan_pwr_ax,power_mW,':',sprintf('%.6g mW',power_mW),'Color',C.mute, ...
                'LineWidth',1,'HandleVisibility','off');
        end

        % 最大链路距离表
        rows_data = {};
        for wi = 1:numel(R.water)
            for ri = 1:numel(R.apertures_m)
                rows_data(end+1,:) = { ...
                    R.water(wi).name, ...
                    sprintf('%.2f',R.apertures_m(ri)*1e3), ...
                     range_label(R.max_range_m(wi,ri),d(end)), ...
                    sprintf('%.3f',R.water(wi).absorption+R.water(wi).scattering)};
            end
        end
        scan_tbl.Data = rows_data;

        % 文字摘要
        ranges = strings(1,numel(R.water));
        for wi = 1:numel(R.water)
            range_m = R.max_range_m(wi,apertureIdx);
            unit = "";
            if range_m > 0, unit = " m"; end
            ranges(wi) = string(R.water(wi).name)+" "+range_label(range_m,d(end))+unit;
        end
        scan_range_lbl.Text = sprintf('BER 参考距离 · 半径 %.2f mm · 发射“1”电平 %.6g mW\n%s', ...
            R.aperture_mm(apertureIdx),R.max_power_W*1e3,strjoin(ranges,'   /   '));
    end

    function label = range_label(range_m, scan_end_m)
        if range_m == 0
            label = '扫描内未达到';
        elseif range_m == scan_end_m
            label = sprintf('≥%.6g',range_m);
        else
            label = sprintf('%.6g',range_m);
        end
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
            opts_b.power_reference = 'on';
            opts_b.fec_threshold = ber_reference;
            opts_b.receiver = collect();
            if ~isempty(current)
                opts_b.aperture_power_on_W = uwld_centered_aperture_power( ...
                    current{mode_result.Value},seed_result.Value,20e-3);
            end
            res = uwld_ber_mitigation(ber_P.Value*1e-6, ber_sigma.Value*1e-6, opts_b);
            draw_ber_compare(res);
        catch err
            show_error(err);
        end
        ber_run_btn.Enable = 'on';
        repaint();
    end

    function draw_ber_compare(res)
        cla(ber_ax);
        n = numel(res.methods);
        positiveBER = res.bers;
        positiveBER(positiveBER<=0) = NaN;
        bar(ber_ax, 1:n, positiveBER);
        ber_ax.YScale = 'log';
        ber_ax.XTick = 1:n;
        ber_ax.XTickLabel = res.methods;
        xlabel(ber_ax,'方案','Color',C.mute);
        ylabel(ber_ax,'BER','Color',C.mute);
        title(ber_ax,sprintf('接收“1”电平 %.3g µW · 比特均值 %.3g µW · %s', ...
            res.P_rx_on_W*1e6,res.P_rx_average_W*1e6,res.receiver.noise_label),'Color',C.text);
        grid(ber_ax,'on');

        % 表格
        basis = {'已知中点的未编码解析','',res.aperture_note, ...
            '接收功率敏感性对照','接收功率敏感性对照'};
        basis{2} = sprintf('%d/%d 信息比特错误 · %d/%d 码字失败', ...
            res.ldpc.errors,res.ldpc.info_bits,res.ldpc.codeword_failures,res.ldpc.codewords);
        tbl_data = cell(n,3);
        for i = 1:n
            b_i = res.bers(i);
            if isnan(b_i)
                ber_str = '待积分';
            elseif b_i == 0 && i == 2
                ber_str = '未观测到误码';
            elseif b_i == 0
                ber_str = '低于浮点范围';
            else
                ber_str = sprintf('%.3e', b_i);
            end
            tbl_data(i,:) = {res.methods{i}, ber_str, basis{i}};
        end
        ber_table.Data = tbl_data;

        set_status(res.recommendation);
    end

    function load_ber_calibration(~,~)
        try
            cal = uwld_calibration();
            ber_R.Value = cal.responsivity_a_w;
            ber_eta.Value = cal.coupling;
            ber_sigma.Value = cal.decision_noise_rms_a * 1e6;
            ber_reference = cal.fec_hard_threshold;
            if cal.calibrated
                set_status(sprintf('已载入实测标定（%s）：R=%.3g A/W，η=%.3g，σ=%.3g µA', ...
                    cal.calibration_date, cal.responsivity_a_w, cal.coupling, cal.decision_noise_rms_a*1e6));
            else
                set_status(sprintf('%s · R=%.3g A/W，η=%.3g，σ=%.3g µA', ...
                    cal.status,cal.responsivity_a_w,cal.coupling,cal.decision_noise_rms_a*1e6));
            end
        catch err
            show_error(err);
        end
    end

    function run_ber_power_scan(~,~)
        ber_power_scan_btn.Enable = 'off'; drawnow;
        try
            P_scan = logspace(-9, -2, 200);  % 1 nW ~ 10 mW
            r = collect();
            r.decision_noise_rms_a = ber_sigma.Value*1e-6;
            r.responsivity_a_w = ber_R.Value;
            r.coupling = ber_eta.Value;
            receiver = uwld_receiver_settings(r);
            ber_base = uwld_ook_midpoint_ber(receiver,P_scan);
            ber_base(ber_base==0) = NaN;

            cla(ber_ax);
            hold(ber_ax,'on');
            semilogy(ber_ax, P_scan*1e6, ber_base,  'Color',C.accent, 'LineWidth',2,'DisplayName','基准OOK');
            yline(ber_ax,ber_reference,'--',sprintf('未编码参考线 %.2g',ber_reference),'Color',C.warn,'LineWidth',1.5);
            xline(ber_ax, ber_P.Value, "-", sprintf('当前 %.1f µW',ber_P.Value),'LineWidth',1.5,'Color',C.warn);
            hold(ber_ax,'off');
            ber_ax.YScale = 'log'; grid(ber_ax,'on');
            xlabel(ber_ax,'OOK “1”电平接收功率 (µW)','Color',C.mute);
            ylabel(ber_ax,'BER','Color',C.mute);
            title(ber_ax,"功率-BER 曲线 · "+string(receiver.noise_label),'Color',C.text);
            legend(ber_ax,'Location','best','TextColor',C.text,'Color',C.white);
            set_status('功率-BER 曲线已绘制');
        catch err
            show_error(err);
        end
        ber_power_scan_btn.Enable = 'on';
        repaint();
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
            tp.power_on_w     = t_P.Value * 1e-6;
            tp.sigma_a        = t_sig.Value * 1e-6;
            tp.responsivity   = t_resp.Value;
            tp.coupling       = t_coup.Value;
            tp.turbulence_model = t_model.Value;
            tp.receiver = collect();
            tp.nu = analysis_nu;
            if ~isempty(analysis_geometry), tp.geometry = analysis_geometry; end
            ts = uwld_turbulence_stats(tp);
            draw_turb_results(ts, tp);
            turb_status_lbl.Text = sprintf('%s · %s · σ_R²=%.3g · 平均 BER=%.3e', ...
                ts.regime,ts.receiver.noise_label,ts.sigma_R2,ts.avg_ber);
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
        repaint();
    end

    function sync_turbulence_inputs(~,~)
        p = collect();
        t_dist.Value = p.distance_m;
        t_lam.Value = p.wavelength_m*1e9;
        t_n.Value = p.water_index;
        t_chi.Value = p.chi_t*double(p.turbulence);
        t_eps.Value = p.epsilon;
        t_omega.Value = p.omega;
        t_ap.Value = p.main_radius_m*1e3;
        update_analysis_receiver();
        analysis_geometry = uwld_turbulence_geometry(p);
        analysis_nu = p.nu;
        turb_status_lbl.Text = sprintf('已读取信道参数 · 横截面轴比 %.4g · Nikishov 平面波参考', ...
            analysis_geometry.projected_ratio);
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
            ts.regime, fading_model_label(ts.model), ts.sigma_R2),'Color',C.text);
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
        if tp.chi_t>0
            xline(turb_ber_ax,tp.chi_t,"-",sprintf('当前 χ_t=%.0e',tp.chi_t), ...
                'LineWidth',1.5,'Color',C.warn);
        end
        yline(turb_ber_ax,ber_reference,'--','未编码 BER 参考线','Color',C.warn,'LineWidth',1.2);
        hold(turb_ber_ax,'off');
        grid(turb_ber_ax,'on');
        xlabel(turb_ber_ax,'温度耗散率 χ_t (K²/s)','Color',C.mute);
        ylabel(turb_ber_ax,'平均 BER','Color',C.mute);
        title(turb_ber_ax,'BER vs 湍流强度（χ_t 扫描）','Color',C.text);

        % 文字摘要：先给结论，谱参数等细节放在下方。
        turb_summary.Value = { ...
            sprintf('湍流强度：%s（平面波 Rytov 方差 σ_R² = %.3g）', ts.regime, ts.sigma_R2), ...
            sprintf('平均 BER：有湍流 %.3e · 无湍流 %.3e · 相差 %.3g', ...
                ts.avg_ber, ts.ber_no_fading, ts.ber_difference), ...
            sprintf('接收功率：“1”电平 %.4g µW · 比特平均 %.4g µW · %s', ...
                ts.power_on_w*1e6,ts.power_bit_average_w*1e6,ts.receiver.noise_label), ...
            sprintf('孔径平均闪烁指数 σ_I² = %.4g · 衰落模型 %s', ts.sigma_I2, fading_model_label(ts.model)), ...
            '', ...
            sprintf('细节 · 折射率谱 %s · Kolmogorov 微尺度 %.3g mm · 菲涅尔尺度 %.3g mm', ...
                ts.spectrum, ts.eta_m*1e3, ts.fresnel_m*1e3), ...
            sprintf('细节 · 等效 C_n² = %.3e m^{-2/3} · Rytov 孔径平均 σ_I² = %.4g（孔径平均因子 %.4g）', ...
                ts.C_n2, ts.sigma_I2_rytov, ts.A_factor)};
    end

    % ── 仿真结果视图（保留原有逻辑）────────────────────────
    function select_result_view(varargin)
        if active_page ~= 2, stop_playback(); return; end
        selected = result_views.SelectedTab;
        if selected == overview
            change_frame();
            return
        end
        stop_playback();
        if selected == receiver && isempty(receiver_view)
            if isempty(current)
                show_receiver_hint('先运行动态仿真，或用底部「载入结果」打开一个动态案例。');
                return
            end
            if numel(current{mode_result.Value}.time_s)<3
                show_receiver_hint('当前是静态结果。接收波形回放需要至少 3 帧的动态仿真结果。');
                return
            end
            show_receiver_hint('正在准备相机帧和接收功率…');
            drawnow nocallbacks
            if ~isempty(receiver_hint), delete(receiver_hint); receiver_hint = []; end
            receiver_view = uwld_receiver_replay(receiver,struct('runs',{current}, ...
                'folder',loaded_folder,'run_index',mode_result.Value,'seed_index',seed_result.Value, ...
                'dose',dose.Value,'frame',frame_result.Value));
        end
    end

    function show_receiver_hint(message)
        if isempty(receiver_hint)
            receiver_hint = data_page(receiver);
            uilabel(receiver_hint,'FontSize',15,'FontColor',C.text, ...
                'HorizontalAlignment','center','WordWrap','on','Tag','uwld_replay_hint');
        end
        receiver_hint.Children(1).Text = message;
    end

    function use_result(data,folder)
        if ~iscell(data), data = {data}; end
        current = data;
        loaded_folder = string(folder);
        if ~isempty(receiver_view), delete(receiver_view); receiver_view = []; end
        set_link_runs(current);
        stop_playback();
        spot_key = {}; trend_key = []; camera_key = {}; trajectory_key = [];
        mode_result.Items = cellfun(@(r) sprintf('%d 级',r.parameters.subharmonic_levels), ...
            current,'UniformOutput',false);
        mode_result.ItemsData = 1:numel(current);
        mode_result.Value = 1; mode_result.Enable = 'on';
        seed_result.Enable = 'on'; frame_result.Enable = 'on';
        dose.Enable = 'on'; camera_noise.Enable = 'on';
        malaga_case.Items = cellfun(@(r) sprintf('%.4g m · %d 级', ...
            r.parameters.distance_m,r.parameters.subharmonic_levels),current,'UniformOutput',false);
        malaga_case.ItemsData = 1:numel(current);
        malaga_case.Value = 1;
        malaga_case.Enable = 'on'; malaga_seed.Enable = 'on'; malaga_radius.Enable = 'on';
        select_malaga_case();
        overview_hint.Visible = 'off';
        results.Visible = 'on';
        result_views.SelectedTab = overview;
        change_result();
        open_page(2);
        save_btn.Enable = 'on';
        switch_view();
    end

    function select_malaga_case(varargin)
        r = current{malaga_case.Value};
        malaga_seed.Items = cellstr(string(r.wave_seeds));
        malaga_seed.ItemsData = 1:numel(r.wave_seeds);
        malaga_seed.Value = 1;
        malaga_radius.Items = cellstr(compose('%.6g mm',r.aperture_radii_m*1e3));
        malaga_radius.ItemsData = 1:numel(r.aperture_radii_m);
        malaga_radius.Value = 1;
        clear_malaga();
    end

    function clear_malaga(varargin)
        cla(malaga_pdf); cla(malaga_cdf);
        malaga_interval.Enable = 'off';
        r = current{malaga_case.Value};
        malaga_summary.Value = {sprintf('孔径固定在光轴上，共 %d 帧接收功率。', numel(r.time_s)), ...
            '拟合至少需要 20 个有变化的正功率帧。'};
        malaga_button.Enable = matlab.lang.OnOffSwitchState(numel(r.time_s)>=20);
    end

    function run_malaga(~,~)
        if active || isempty(current), return; end
        r = current{malaga_case.Value};
        metrics = r.waves{malaga_seed.Value}.metrics;
        name = sprintf('aperture%d_joint_w',malaga_radius.Value);
        malaga_summary.Value = {'正在拟合当前功率时序…'};
        drawnow limitrate nocallbacks
        reference_label = '';
        try
            power = metrics.(name);
            p = r.parameters;
            names = {'chi_t','epsilon','omega','nu','waist_m','turbulence'};
            if all(isfield(p,names))
                p.main_radius_m = r.aperture_radii_m(malaga_radius.Value);
                diagnostic = uwld_derived_channel(p);
                reference_label = sprintf('参考：同孔径、各向同性平面波的闪烁指数 %.4g', ...
                    diagnostic.reference_scintillation);
            end
            fit = uwld_fit_malaga(power,16,true);
            h = fit.normalized_power;
            grid_h = linspace(h(1),h(end),320);
            pdf_m = exp(uwld_malaga_distribution(grid_h,fit.alpha,fit.beta,fit.coherent_fraction));
            model_si = (1+1/fit.alpha)*(2-(1-1/fit.beta)*fit.coherent_fraction^2)-1;
            spread = 2.5*sqrt(model_si);
            cdf_h = linspace(max(eps,min(h(1),1-spread)),max(h(end),1+spread),480);
            cdf_m = uwld_malaga_distribution(cdf_h,fit.alpha,fit.beta,fit.coherent_fraction,'cdf');
            cdf_ln = .5*erfc(-(log(cdf_h)-fit.lognormal_mu)/(sqrt(2)*fit.lognormal_sigma));
            cla(malaga_pdf); cla(malaga_cdf);
            hold(malaga_pdf,'on');
            histogram(malaga_pdf,h,'Normalization','pdf','FaceColor',C.accent, ...
                'EdgeColor','none','DisplayName','正功率样本');
            plot(malaga_pdf,grid_h,pdf_m,'LineWidth',2,'DisplayName','Málaga');
            hold(malaga_pdf,'off');
            hold(malaga_cdf,'on');
            stairs(malaga_cdf,[h(1);h],[0;(1:numel(h))'/numel(h)], ...
                'LineWidth',1.5,'DisplayName','经验分布');
            plot(malaga_cdf,cdf_h,cdf_m,'LineWidth',2,'DisplayName','Málaga');
            plot(malaga_cdf,cdf_h,cdf_ln,'--','LineWidth',1.5,'DisplayName','对数正态');
            hold(malaga_cdf,'off');
            for ax = [malaga_pdf malaga_cdf]
                xlabel(ax,'固定孔径功率 / 正功率均值');
                grid(ax,'on'); legend(ax,'Location','best');
            end
            ylabel(malaga_pdf,'概率密度'); ylabel(malaga_cdf,'累积概率');
            ylim(malaga_cdf,[0 1]);
            malaga_summary.Value = { ...
                sprintf('拟合参数 α = %.4g · β = %d · Ω′ = %.4g',fit.alpha,fit.beta,fit.coherent_fraction), ...
                sprintf('拟合偏差（KS 距离，越小越好）：Málaga %.4f · 对数正态 %.4f', ...
                fit.ks_malaga,fit.ks_lognormal), ...
                sprintf('样本：正功率帧 %d/%d · 零功率帧 %.2f%%', ...
                fit.positive_count,fit.sample_count,100*fit.zero_fraction), ...
                reference_label};
            malaga_summary.Tooltip = ['KS 距离只描述这一段序列的拟合偏差，相邻帧之间相关。' ...
                'Ω′ 是分布参数，实际相干份额需要另行标定。'];
            if fit.search_boundary
                malaga_summary.Value(end+1) = {'α 或 β 接近本轮搜索边界，参数估计仅供诊断。'};
            end
            malaga_interval.Enable = 'on';
        catch err
            clear_malaga();
            malaga_summary.Value = {err.message,reference_label};
        end
    end

    function run_malaga_interval(~,~)
        if isempty(current), return; end
        r = current{malaga_case.Value};
        m = r.waves{malaga_seed.Value}.metrics;
        power = m.(sprintf('aperture%d_joint_w',malaga_radius.Value));
        malaga_interval.Enable = 'off';
        state_cleanup = onCleanup(@() set(malaga_interval,'Enable','on'));
        drawnow limitrate nocallbacks
        try
            ci = uwld_malaga_intervals(power,16,40);
            lo = ci.limits(1,:); hi = ci.limits(2,:);
            malaga_summary.Value(end+1) = {sprintf( ...
                '移动块区间 · α [%.3g, %.3g] · β [%g, %g] · Ω′ [%.3g, %.3g] · 块长 %d 帧', ...
                lo(1),hi(1),lo(2),hi(2),lo(3),hi(3),ci.block_size)};
        catch err
            malaga_summary.Value(end+1) = {err.message};
        end
        clear state_cleanup
    end

    function change_result(varargin)
        stop_playback();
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
        if isempty(current)||active_page~=2||result_views.SelectedTab~=overview, return; end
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
        stop_playback();
        change_frame();
    end

    function update_spot(r,idx,sidx,j)
        component_name = component.Value;
        keyed_frame = j;
        [motion,~] = uwld_camera_model(r.parameters);
        if strcmp(component_name,'散射标准误') || (strcmp(component_name,'散射均值') && motion=="fixed")
            keyed_frame = 0;
        end
        next = {idx,sidx,keyed_frame,component_name,scale.Value,spot_view.Value};
        if isequal(spot_key,next), return; end
        switch component_name
            case '动态弹道'
                [im,x] = plot_grid(r.waves{sidx}.ballistic_map_w(:,:,j),r.x_m,r.parameters.display);
            case '散射均值'
                [im,x] = plot_grid(uwld_halo_frame(r,sidx,j),r.x_m,r.parameters.display);
            case '散射标准误'
                x = r.x_m;
                if strcmp(r.parameters.display,'half')
                    im = r.scattering.map_half_se_w; x = half_axis(x);
                else
                    im = r.scattering.map_se_w;
                end
            otherwise
                map = r.waves{sidx}.ballistic_map_w(:,:,j)+uwld_halo_frame(r,sidx,j);
                [im,x] = plot_grid(map,r.x_m,r.parameters.display);
        end
        dx = abs(x(2)-x(1));
        density = im/dx^2;
        label = component_name+" (W/m²)";
        if motion=="comoving" && strcmp(component_name,'散射标准误')
            label = "基底光晕标准误 (W/m²)";
        end
        if strcmp(spot_view.Value,'3d')
            spot_artist = update_surface(image_ax,spot_artist,x,density,label);
        else
            if isgraphics(spot_artist,'surface'), delete(spot_artist); end
            spot_artist = update_image(image_ax,spot_artist,x,density,label);
        end
        update_scale(image_ax,density,strcmp(scale.Value,'对数色标'));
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
                'LineWidth',1.45,'MarkerSize',2.5,'DisplayName',names_ap(i));
        end
        hold(power_ax,'off')
        power_marker = xline(power_ax,r.time_s(1),'--','Color',[.5 .6 .7], ...
            'HandleVisibility','off','Tag','uwld_power_frame');
        xlabel(power_ax,'时间 (s)'); ylabel(power_ax,'接收功率 (µW)');
        title(power_ax,'孔径接收功率'); grid(power_ax,'on');
        legend(power_ax,'Location','best');
        st = r.series{sidx};
        power_summary.Data = [compose('%.3g mm',r.aperture_radii_m(:)*1e3), ...
            compose('%.4g',st.mean_w(:)*1e6),compose('%.3g',st.sd_w(:)*1e6), ...
            compose('%.3g',st.scintillation(:))];
        center_line = string(sprintf('光斑质心漂移 RMS %.3g µm · 光斑半径 x/y %.3g / %.3g mm', ...
            st.centroid_rms_m*1e6,st.mean_width_m*1e3));
        [motion,truthReference] = uwld_camera_model(r.parameters);
        if strcmp(r.parameters.display,'half')
            relative = r.scattering.relative_half_l2_se;
        else
            relative = r.scattering.relative_l2_se;
        end
        if strcmp(r.parameters.mode,'preview')
            precision = "解析预览：理想高斯光束，只含弹道衰减";
        elseif ~(r.parameters.mie && r.parameters.scattering>0)
            precision = "散射关闭";
        elseif isfinite(relative)
            precision = string(sprintf('散射图统计误差 %.3g%%（宜低于 10%%）',100*relative));
        else
            precision = "散射图统计误差无法从本次样本估计";
        end
        if motion=="comoving" && r.parameters.mie && r.parameters.scattering>0
            precision = "光晕随光束平移 · " + precision;
        end
        tail = strings(0);
        if truthReference=="ballistic", tail(end+1) = "定位参考：弹道质心"; end
        tips = "质心与半径按弹道光加散射光晕的联合光斑计算，半径为二阶矩半径。" + newline + ...
            "散射图统计误差是散射均值图的 L2 相对标准误。";
        if isfield(r,'execution')
            timing = r.execution;
            tail(end+1) = sprintf('用时 %.2f s',timing.elapsed_s);
            tips = tips + newline + sprintf('波动场缓存命中 %d/%d · 散射缓存 %s', ...
                nnz(timing.wave_cache_hits),numel(timing.wave_cache_hits), ...
                cache_message(timing.scatter_cache_hit,r.parameters));
        end
        summary_txt = [center_line; precision];
        if ~isempty(tail), summary_txt(end+1) = strjoin(tail,' · '); end
        motion_summary.Text = join(summary_txt,newline);
        motion_summary.Tooltip = tips;
        trend_key = next;
    end

    function update_camera(r,idx,sidx,j)
        next = {idx,sidx,j,dose.Value,camera_noise.Value};
        if isequal(camera_key,next), return; end
        [halo,fieldInfo] = uwld_halo_frame(r,sidx,j);
        data = r.waves{sidx}.ballistic_map_w(:,:,j)+halo;
        [camera_data,camera_x] = plot_grid(data,r.x_m,r.parameters.display);
        cameraConfig = struct('dose',dose.Value,'seed',r.wave_seeds(sidx), ...
            'level',r.parameters.subharmonic_levels,'noise_enabled',camera_noise.Value);
        [~,truthReference] = uwld_camera_model(r.parameters);
        truthLabel = '联合光斑质心';
        if truthReference=="ballistic"
            cameraConfig.truth_m = fieldInfo.ballistic_center_m;
            truthLabel = '弹道光斑质心';
        end
        camera = uwld_localize(camera_data,camera_x,cameraConfig,j);
        camera_artist = update_image(camera_ax,camera_artist,camera_x,camera.image_e,'相机观测 (电子数)');
        if isempty(truth_artist)||~isgraphics(truth_artist)
            truth_artist = line(camera_ax,NaN,NaN,'Color','w','Marker','+', ...
                'LineStyle','none','MarkerSize',12,'LineWidth',1.6,'DisplayName','物理光斑质心');
            estimate_artist = line(camera_ax,NaN,NaN,'Color','c','Marker','x', ...
                'LineStyle','none','MarkerSize',9,'LineWidth',1.5,'DisplayName','相机估计质心');
        end
        set(truth_artist,'XData',1000*camera.truth_m(1),'YData',1000*camera.truth_m(2),'DisplayName',truthLabel);
        set(estimate_artist,'XData',1000*camera.estimates_m(:,1),'YData',1000*camera.estimates_m(:,2));
        m = r.waves{sidx}.metrics;
        trajectory_x = m.center_x_m;
        trajectory_y = m.center_y_m;
        if truthReference=="ballistic" && ismember('ballistic_center_x_m',m.Properties.VariableNames)
            trajectory_x = m.ballistic_center_x_m;
            trajectory_y = m.ballistic_center_y_m;
        end
        if isempty(trajectory_artist)||~isgraphics(trajectory_artist)
            trajectory_artist = line(center_ax,NaN,NaN,'Color',C.accent);
            trajectory_marker = line(center_ax,NaN,NaN,'Marker','o','LineStyle','none', ...
                'Color',C.err,'LineWidth',1.4,'Tag','uwld_center_frame');
            axis(center_ax,'equal'); grid(center_ax,'on');
            xlabel(center_ax,'x (mm)'); ylabel(center_ax,'y (mm)');
        end
        if ~isequal(trajectory_key,[idx,sidx])
            set(trajectory_artist,'XData',1000*trajectory_x,'YData',1000*trajectory_y);
            title(center_ax,[truthLabel '轨迹']);
            trajectory_key = [idx,sidx];
        end
        set(trajectory_marker,'XData',1000*trajectory_x(j),'YData',1000*trajectory_y(j));
        location_view.Text = sprintf('定位误差 %.3g px（全窗质心）· %.3g px（连通域）',camera.error_px);
        location_view.Tooltip = sprintf('图中 + 为参考质心，× 为相机估计。参考质心 x/y = %.5g / %.5g mm。', ...
            1000*camera.truth_m);
        camera_key = next;
    end

    function play_frames(varargin)
        if active || isempty(current) || active_page~=2 || result_views.SelectedTab~=overview
            return
        end
        if ~isempty(play_timer) && strcmp(play_timer.Running,'on')
            stop_playback();
            return
        end
        r = current{mode_result.Value};
        frame_count = numel(r.time_s);
        if frame_count<=1, return; end
        if frame_result.Value>=frame_count
            frame_result.Value = 1;
            change_frame();
        end
        if isempty(play_timer)
            play_timer = timer('Tag','uwld_spot_playback','ExecutionMode','fixedRate', ...
                'BusyMode','drop','TimerFcn',@advance_playback);
        end
        period = max(.04,1/r.parameters.fps);
        play_timer.Period = period;
        play_timer.StartDelay = period;
        play_button.Text = '‖ 暂停';
        start(play_timer);
    end

    function advance_playback(source,~)
        if ~isvalid(window) || strcmp(source.Running,'off'), return; end
        if active_page~=2 || result_views.SelectedTab~=overview
            stop_playback();
            return
        end
        try
            frame_count = numel(current{mode_result.Value}.time_s);
            frame_result.Value = min(frame_result.Value+1,frame_count);
            change_frame();
            if frame_result.Value>=frame_count, stop_playback(); end
        catch err
            stop_playback();
            if isvalid(window), show_error(err); end
        end
    end

    function stop_playback()
        if ~isempty(play_timer) && strcmp(play_timer.Running,'on')
            stop(play_timer);
        end
        play_button.Text = '▶ 播放';
    end

    function delete_playback(~,~)
        if ~isempty(play_timer)
            stop(play_timer);
            delete(play_timer);
        end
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
    ax.YDir = 'normal'; view(ax,2); axis(ax,'image'); grid(ax,'off');
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    colormap(ax,'parula'); colorbar(ax);
else
    if ~isequal(artist.XData,bounds)||~isequal(size(artist.CData),size(data))
        set(artist,'XData',bounds,'YData',bounds,'CData',data); axis(ax,'image');
    else
        artist.CData = data;
    end
end
if ~strcmp(ax.Title.String,label), ax.Title.String = label; end
end

function artist = update_surface(ax,artist,x,data,label)
mm = 1e3*x(:).';
if isempty(artist) || ~isgraphics(artist,'surface')
    if isgraphics(artist), delete(artist); end
    artist = surface(ax,'XData',mm,'YData',mm','ZData',data,'CData',data, ...
        'EdgeColor','none','FaceColor','interp');
    axis(ax,'normal'); axis(ax,'tight');
    pbaspect(ax,[1 1 0.72]);
    view(ax,[-37.5 30]);
    grid(ax,'on');
    xlabel(ax,'x (mm)'); ylabel(ax,'y (mm)');
    colormap(ax,'parula'); colorbar(ax);
else
    if ~isequal(artist.XData,mm)
        set(artist,'XData',mm,'YData',mm','ZData',data,'CData',data);
        axis(ax,'tight');
    else
        set(artist,'ZData',data,'CData',data);
    end
end
if ~strcmp(ax.ZLabel.String,label)
    zlabel(ax,label);
    title(ax,label+" · 三维");
end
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

function label = fading_model_label(model)
% 衰落模型的界面名称。
names = struct('lognormal','对数正态','gamma_gamma','Gamma-Gamma');
label = string(model);
if isfield(names,char(model)), label = string(names.(char(model))); end
end
