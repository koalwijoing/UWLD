function verify_ui
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
fig = uwld_app('off');
cleanup = onCleanup(@() delete(fig));
f = @(tag) findall(fig,'Tag',tag);
set(f('uwld_param_grid'),'Value',96);
set(f('uwld_param_frames'),'Value',22);
set(f('uwld_param_layers'),'Value',160);
set(f('uwld_param_subharmonic_levels'),'Value',3);
set(f('uwld_param_mie'),'Value',false);
set(f('uwld_param_main_radius_m'),'Value',.55);
set(f('uwld_param_comparison_radius_m'),'Value',3);
set(f('uwld_param_anisotropy_ratio'),'Value',3);
set(f('uwld_param_eddy_tilt_deg'),'Value',40);
set(f('uwld_param_eddy_azimuth_deg'),'Value',55);
channel_tab = findall(fig,'Type','uitab','Title','信道');
channel_tab.Parent.SelectedTab = channel_tab;
drawnow
exportapp(fig,fullfile(out,'信道设置.png'));
start = f('uwld_start');
start.ButtonPushedFcn(start,[]);
assert(strcmp(f('uwld_status').Text,'仿真已完成'));
save_result = findall(fig,'Type','uibutton','Text','导出结果');
assert(strcmp(save_result.Enable,'on'));
nav = f('uwld_nav_analysis');
nav.ButtonPushedFcn(nav,[]);
fit_tab = findall(fig,'Type','uitab','Title','Málaga 拟合');
fit_tab.Parent.SelectedTab = fit_tab;
fit_button = f('uwld_fit_malaga');
assert(strcmp(fit_button.Enable,'on') && f('uwld_malaga_radius').Value==1);
fit_button.ButtonPushedFcn(fit_button,[]);
summary = string(f('uwld_malaga_summary').Value);
assert(any(contains(summary,'22/22')) && any(contains(summary,'KS 距离')));
names = get(f('uwld_malaga_cdf').Children,'DisplayName');
assert(isequal(sort(string(names(:))),sort(["Málaga";"对数正态";"经验分布"])));
assert(numel(findall(f('uwld_malaga_pdf'),'Type','histogram'))==1);
drawnow
exportapp(fig,fullfile(out,'Málaga拟合.png'));
% 改选孔径后不得继续展示上一孔径的拟合图。
selector = f('uwld_malaga_radius');
selector.Value = 2;
selector.ValueChangedFcn(selector,[]);
assert(isempty(findall(f('uwld_malaga_pdf'),'Type','histogram')));
fprintf('GUI PASS anisotropic q=3 run, 22/22 fitted frames, stale plots cleared.\n');
end
