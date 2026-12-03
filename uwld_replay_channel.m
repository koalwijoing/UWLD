function ch = uwld_replay_channel(r,seedIndex,session)
% 接收回放各对准方法逐帧孔径功率中的弹道光、散射光两部分，以及各孔径散射光的到达时延分布，
% 供 uwld_replay_modem 构造逐帧信道抽头。
% 固定在光轴、沿用上一帧、匀速预测取自跟踪表；滤波保护按其指令位置，以与
% uwld_protected_receiver_stream 相同的方式重新积分。两部分之和须与回放功率逐位相同。
% delay{a} 为静态居中孔径普通 MC 的散射到达（delay_s、power_w），与 uwld_modem_replay 的抽头
% 来源相同；没有到达记录（无颗粒散射、解析预览或旧归档）时为空，散射光按零时延处理。
arguments
    r (1,1) struct
    seedIndex (1,1) double {mustBeInteger,mustBePositive}
    session (1,1) struct
end
F = numel(session.frame0);
radii = session.radii_m;
A = numel(radii);
methods = session.methods;
rows = session.rows;
ch = struct('ballistic_w',NaN(F,numel(methods),A),'scatter_w',NaN(F,numel(methods),A), ...
    'protected_ballistic_w',[],'protected_scatter_w',[],'delay',{cell(1,A)});
for a = 1:A
    for m = 1:numel(methods)
        selected = rows(rows.method==methods(m) & rows.radius_m==radii(a),:);
        assert(isequal(selected.frame,session.frame0),'UWLD:ReplayChannel','跟踪表缺失帧或存在重复帧。');
        ch.ballistic_w(:,m,a) = selected.ballistic_w;
        ch.scatter_w(:,m,a) = selected.scatter_w;
    end
end
assert(isequaln(ch.ballistic_w+ch.scatter_w,session.power_w),'UWLD:ReplayChannel', ...
    '弹道光与散射光之和与回放功率不一致。');

if isfield(session,'protected')
    centers = session.protected.command_xy_m;
    x = reshape(r.x_m,1,[]);
    edges = reshape(r.edges_m,1,[]);
    pitch = mean(diff(edges));
    field = r.waves{seedIndex}.ballistic_map_w;
    pb = NaN(F,1,A);
    ps = NaN(F,1,A);
    for k = 1:F
        frame = field(:,:,k);
        halo = uwld_halo_frame(r,seedIndex,k);
        for a = 1:A
            disk = uwld_disk_cells(x,edges,pitch,radii(a),centers(k,:));
            if isempty(disk.index), continue; end
            pb(k,1,a) = sum(disk.weight.*frame(disk.index));
            ps(k,1,a) = sum(disk.weight.*halo(disk.index));
        end
    end
    assert(isequaln(pb+ps,session.protected.power_w),'UWLD:ReplayChannel', ...
        '滤波保护的弹道光与散射光之和与回放功率不一致。');
    ch.protected_ballistic_w = pb;
    ch.protected_scatter_w = ps;
end

p = r.parameters;
if isfield(r,'scattering') && isfield(r.scattering,'arrivals') && isfield(p,'mie') && p.mie ...
        && p.scattering>0 && ~strcmp(p.mode,'preview')
    [found,column] = ismember(radii,r.aperture_radii_m);
    for a = find(found(:).')
        arrivals = vertcat(r.scattering.arrivals{:,column(a)});
        if isempty(arrivals), continue; end
        delay = vertcat(arrivals.excess_delay_s);
        power = vertcat(arrivals.power_w)/numel(arrivals);
        if isempty(delay) || ~(sum(power)>0), continue; end
        ch.delay{a} = struct('delay_s',delay,'power_w',power);
    end
end
end
