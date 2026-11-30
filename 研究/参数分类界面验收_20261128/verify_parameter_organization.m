function verify_parameter_organization
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root);
h = uwld_parameter_help();
assert(height(h)==numel(unique(h.key)));
f = uwld_app('off');
cleanup = onCleanup(@()delete(f)); %#ok<NASGU>
f.Position(3:4) = [1240 790];
get = @(tag) tagged(f,tag);
for i = 1:height(h)
    key = char(h.key(i));
    tag = ["uwld_param_"+string(key), "uwld_profile_"+string(key),"uwld_"+string(key)];
    pick = [];
    for k=1:numel(tag)
        hit = findall(f,'Tag',tag(k));
        if ~isempty(hit), pick = hit; break; end
    end
    assert(isscalar(pick) && contains(string(pick.Tooltip),h.detail(i)), ...
        'Missing setup input or contextual tooltip: %s',key);
end
defaults = uwld_defaults();
assert(get('uwld_param_input_w').Value==defaults.input_w*1e3);
assert(get('uwld_param_window_m').Value==defaults.window_m*1e3);
assert(get('uwld_param_decision_noise_rms_a').Value==defaults.decision_noise_rms_a*1e6);
assert(get('uwld_param_noise_bandwidth_hz').Value==defaults.noise_bandwidth_hz/1e6);
setup = get('uwld_setup_comm');
assert(containing_tab(get('uwld_param_noise_model'))==setup);
assert(containing_tab(get('uwld_param_main_radius_m'))==get('uwld_setup_rx'));
assert(containing_tab(get('uwld_param_source_x_m'))==get('uwld_setup_tx'));
setup.Parent.SelectedTab = setup;
noise = get('uwld_param_noise_model');
band = get('uwld_param_noise_bandwidth_hz');
sigma = get('uwld_param_decision_noise_rms_a');
assert(strcmp(noise.Value,'equivalent') && strcmp(band.Enable,'off') && strcmp(sigma.Enable,'on'));
noise.Value = 'physical';
noise.ValueChangedFcn(noise,[]);
assert(strcmp(band.Enable,'on') && strcmp(sigma.Enable,'off'));
assert(contains(get('uwld_param_noise_bandwidth_hz').Tooltip,'MHz'));
drawnow;
exportapp(f,fullfile(out,'通信与噪声设置.png'));
guide = get('uwld_setup_guide');
guide.Parent.SelectedTab = guide;
guide.Parent.SelectionChangedFcn(guide.Parent,[]);
group = get('uwld_guide_category');
tab = get('uwld_guide_parameters');
groups = unique(h.group,'stable');
for g = 1:numel(groups)
    group.Value = char(groups(g));
    group.ValueChangedFcn(group,[]);
    assert(size(tab.Data,1)==nnz(h.group==groups(g)) && size(tab.Data,2)==3);
end
group.Value = '通信与噪声';
group.ValueChangedFcn(group,[]);
row = find(string(tab.UserData.key)=="decision_noise_rms_a");
tab.CellSelectionCallback(tab,struct('Indices',[row,1]));
heading = get('uwld_guide_heading');
detail = get('uwld_guide_detail');
assert(contains(heading.Text,'未启用') && any(contains(detail.Value,'只在等效高斯模式生效')));
drawnow;
exportapp(f,fullfile(out,'参数说明与适用条件.png'));
fprintf('PASS parameter help: %d controls, 5 categories, current values and selected detail\n',height(h));
noise.Value = 'equivalent';
noise.ValueChangedFcn(noise,[]);
mode = get('uwld_param_mode');
mode.Value = 'preview';
distance = get('uwld_param_distance_m');
distance.Value = 7;
start = get('uwld_start');
start.ButtonPushedFcn(start,[]);
status = get('uwld_status');
assert(strcmp(status.Text,'仿真已完成'));
source = get('uwld_result_source');
assert(contains(source.Text,'7 m') && contains(source.Text,'532 nm'));
fprintf('PASS actual GUI preview collected relocated parameters and finished\n');
end

function w = tagged(f,tag)
w = findall(f,'Tag',tag);
assert(isscalar(w),'Missing UI Tag %s',tag);
end


function t = containing_tab(t)
while ~isa(t,'matlab.ui.container.Tab'), t = t.Parent; end
end
