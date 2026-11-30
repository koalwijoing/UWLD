function samples = uwld_source_pointing(p,time_s)
% 输出 [x m, y m, x rad, y rad]。时序为相对静态发射设置的附加偏移。
fields = {'source_x_m','source_y_m','tilt_x_rad','tilt_y_rad'};
base = zeros(1,4);
for i = 1:4
    if isfield(p,fields{i}), base(i) = p.(fields{i}); end
end
validateattributes(base,{'double'},{'real','finite'});
samples = repmat(base,numel(time_s),1);
if isfield(p,'pointing_series') && ~isempty(p.pointing_series)
    motion = p.pointing_series;
    validateattributes(motion,{'numeric'},{'real','finite','2d','ncols',5});
    assert(size(motion,1)>=2 && all(diff(motion(:,1))>0) && ...
        motion(1,1)<=min(time_s) && motion(end,1)>=max(time_s), ...
        'UWLD:PointingTime','指向记录时间须递增且覆盖所有仿真帧。');
    samples = samples+interp1(motion(:,1),motion(:,2:5),time_s(:),'linear');
end
assert(all(abs(samples(:,3:4))<.1,'all'), ...
    'UWLD:PointingAngle','近轴传播角度须小于 100 mrad。');
end
