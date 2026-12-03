function probe_malaga(folder)
% 复现 各向异性与Málaga验收/verify_ui.m 第 1–33 行，打印 Málaga 摘要，查看第 34 行断言失败的原因。
restoredefaultpath; addpath('E:\UWLD','-begin');
if ~strcmpi(folder,'E:\UWLD'), addpath(folder,'-begin'); end
clear functions %#ok<CLFUNC>
fig = uwld_app('off');
cleanup = onCleanup(@() delete(fig));
f = @(tag) findall(fig,'Tag',tag);
set(f('uwld_param_grid'),'Value',96); set(f('uwld_param_frames'),'Value',22);
set(f('uwld_param_layers'),'Value',160); set(f('uwld_param_subharmonic_levels'),'Value',3);
set(f('uwld_param_mie'),'Value',false); set(f('uwld_param_main_radius_m'),'Value',.55);
set(f('uwld_param_comparison_radius_m'),'Value',3); set(f('uwld_param_anisotropy_ratio'),'Value',3);
set(f('uwld_param_eddy_tilt_deg'),'Value',40); set(f('uwld_param_eddy_azimuth_deg'),'Value',55);
start = f('uwld_start'); start.ButtonPushedFcn(start,[]);
nav = f('uwld_nav_analysis'); nav.ButtonPushedFcn(nav,[]);
fit_button = f('uwld_fit_malaga'); fit_button.ButtonPushedFcn(fit_button,[]);
fprintf('PROBE %s: %s\n',folder,strjoin(string(f('uwld_malaga_summary').Value),' / '));
end
