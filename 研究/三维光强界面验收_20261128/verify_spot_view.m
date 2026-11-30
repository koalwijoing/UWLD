function verify_spot_view
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
source = fullfile(fileparts(out),'5m与10m同条件验证_20261127');
archived = dir(fullfile(source,'UWLD_20261127_193539*'));
assert(isscalar(archived));
folder = fullfile(archived.folder,archived.name);
reference = uwld_load_results(folder);
r = reference{1};

% 用已归档案例走实际「载入结果」回调。夹具只代替目录选择。
fixture = tempname;
mkdir(fixture);
picker = fullfile(fixture,'uigetdir.m');
fid = fopen(picker,'w','n','UTF-8');
fprintf(fid,'function folder = uigetdir(varargin)\nfolder = ''%s'';\nend\n', ...
    strrep(folder,'''',''''''));
fclose(fid);
addpath(fixture,'-begin');
cleanup_picker = onCleanup(@() remove_picker(fixture,picker));

fig = uwld_app('off');
cleanup_fig = onCleanup(@() delete(fig));
get_tag = @(tag) findall(fig,'Tag',tag);
load_button = findall(fig,'Type','uibutton','Text','载入结果');
load_button.ButtonPushedFcn(load_button,[]);
clear cleanup_picker
assert(contains(get_tag('uwld_result_source').Text,'已载入'));
ax = get_tag('uwld_spot_axes');
mode = get_tag('uwld_spot_view');
component = get_tag('uwld_component');
scale = get_tag('uwld_spot_scale');
frame = get_tag('uwld_result_frame');
seed = get_tag('uwld_result_seed');
expect = @(j,s) expected_density(r.waves{s}.ballistic_map_w(:,:,j)+r.scattering.map_w,r);

assert(strcmp(mode.Value,'2d'));
assert(isequal(only_artist(ax,'image').CData,expect(1,1)));
set_value(frame,25);
xy = only_artist(ax,'image');
assert(isequal(xy.CData,expect(25,1)));
drawnow
exportapp(fig,fullfile(out,'二维光斑.png'));

set_value(mode,'3d');
surface = only_artist(ax,'surface');
assert(isempty(findall(ax,'Type','image')));
assert(isequal(surface.ZData,xy_data(r,25,1)));
assert(isequal(surface.ZData,surface.CData));
assert(contains(ax.ZLabel.String,'W/m²'));
assert(frame.Value==25 && seed.Value==1);
drawnow
exportapp(fig,fullfile(out,'三维光强.png'));
exportgraphics(ax,fullfile(out,'三维光斑单图.png'),'Resolution',180);

view(ax,[-25 50]);
set_value(frame,42);
assert(isequal(only_artist(ax,'surface'),surface));
assert(isequal(surface.ZData,expect(42,1)));
assert(isequal(ax.View,[-25 50]));
set_value(seed,2);
assert(frame.Value==42);
assert(isequal(surface.ZData,expect(42,2)));
set_value(component,'散射均值');
scatter = expected_density(r.scattering.map_w,r);
assert(isequal(surface.ZData,scatter));
set_value(frame,45);
assert(isequal(surface.ZData,scatter));
set_value(scale,'对数色标');
assert(strcmp(ax.ColorScale,'log'));
assert(isequal(surface.ZData,scatter));
set_value(component,'散射标准误');
dx = grid_spacing(r);
assert(isequal(surface.ZData,r.scattering.map_half_se_w/dx^2));
set_value(mode,'2d');
assert(isempty(findall(ax,'Type','surface')));
assert(isequal(only_artist(ax,'image').CData,r.scattering.map_half_se_w/dx^2));
assert(isequal(ax.View,[0 90]));
assert(frame.Value==45 && seed.Value==2);
fprintf('PASS archived 5 m, exact data in both views, frames and seed synchronized, logs and exports.\n');
end

function result = xy_data(r,frame,seed)
result = expected_density(r.waves{seed}.ballistic_map_w(:,:,frame)+r.scattering.map_w,r);
end

function density = expected_density(map,r)
assert(strcmp(r.parameters.display,'half'));
blocks = map(1:2:end,1:2:end)+map(2:2:end,1:2:end) ...
       + map(1:2:end,2:2:end)+map(2:2:end,2:2:end);
density = blocks/grid_spacing(r)^2;
end

function dx = grid_spacing(r)
x = (r.x_m(1:2:end)+r.x_m(2:2:end))/2;
dx = x(2)-x(1);
end

function artist = only_artist(ax,name)
artist = findall(ax,'Type',name);
assert(isscalar(artist),'Expected exactly one %s artist.',name);
end

function set_value(control,value)
control.Value = value;
control.ValueChangedFcn(control,[]);
end

function remove_picker(folder,picker)
rmpath(folder);
clear uigetdir
delete(picker);
rmdir(folder);
end
