function verify_comoving_gui
here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(fileparts(here)));
addpath(root,'-begin');
fig = uwld_app('off');
cleanup = onCleanup(@() delete(fig)); %#ok<NASGU>
quick = {'grid',96;'frames',4;'layers',20;'packets',1024;'directions',8;'source_x_m',0.15};
p = uwld_defaults();
for k=1:size(quick,1)
    key = quick{k,1};
    widget = findall(fig,'Tag',['uwld_param_' key]);
    widget.Value = quick{k,2};
    if ~isempty(widget.ValueChangedFcn), feval(widget.ValueChangedFcn,widget,[]); end
    p.(key) = quick{k,2};
end
p.source_x_m = p.source_x_m*1e-3;
r = uwld_run(p);
button = findall(fig,'Tag','uwld_start');
feval(button.ButtonPushedFcn,button,[]);
ax = findall(fig,'Tag','uwld_spot_axes');
cam = findall(fig,'Tag','uwld_camera_axes');
component = findall(fig,'Tag','uwld_component');
frame = findall(fig,'Tag','uwld_result_frame');
assert(strcmp(frame.Enable,'on'));
component.Value = '散射均值';
feval(component.ValueChangedFcn,component,[]);
im = findall(ax,'Type','image');
first = im.CData;
frame.Value = 4;
feval(frame.ValueChangedFcn,frame,[]);
assert(~isequal(first,im.CData),'散射图切帧后没有刷新。');
H = uwld_halo_frame(r,1,4);
dx = 2*mean(diff(r.x_m));
assert(max(abs(im.CData-bin_half(H)/dx^2),[],'all')<1e-8);
component.Value = '联合光斑';
feval(component.ValueChangedFcn,component,[]);
F = r.waves{1}.ballistic_map_w(:,:,4);
assert(max(abs(im.CData-bin_half(F+H)/dx^2),[],'all')<1e-8);
m = r.waves{1}.metrics;
marker = findall(cam,'Type','line','DisplayName','弹道光斑质心');
assert(abs(marker.XData-1e3*m.ballistic_center_x_m(4))<1e-11);
assert(abs(marker.YData-1e3*m.ballistic_center_y_m(4))<1e-11);
views = findall(fig,'Tag','uwld_result_views');
views.SelectedTab = findall(views,'Tag','uwld_result_receiver');
feval(views.SelectionChangedFcn,views,[]);
assert(~isempty(findall(fig,'Tag','uwld_replay_status')));
views.SelectedTab = findall(views,'Tag','uwld_result_overview');
feval(views.SelectionChangedFcn,views,[]);
drawnow;
exportapp(fig,fullfile(here,'5m随动光晕界面.png'));
fprintf('PASS R2025a GUI: frame refresh, halo/joint power density, ballistic marker, receiver replay\n');
end

function B = bin_half(A)
B = A(1:2:end,1:2:end)+A(2:2:end,1:2:end)+A(1:2:end,2:2:end)+A(2:2:end,2:2:end);
end
