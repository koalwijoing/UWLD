function rnv_recon(root)
% 第 0 步只读复核：读取旧档、建立接收会话、核对帧掩码/功率口径/历史误码数。
% 只写本目录 work/ 下的缓存，不改动生产代码与历史数据。
if nargin<1, root = 'E:/UWLD/研究/接收链噪声标定_20261127_150521'; end
addpath('E:/UWLD','-begin');
fprintf('MATLAB_VERSION: %s (%s)\n', version, version('-release'));
fprintf('WHICH_replay: %s\n', which('uwld_replay_ook'));
fprintf('WHICH_replay_ldpc: %s\n', which('uwld_replay_ook_ldpc'));
fprintf('WHICH_receiver_session: %s\n', which('uwld_receiver_session'));
d = dir('E:/UWLD/结果/UWLD_20261125_195750*');
assert(isscalar(d),'旧档目录不唯一');
archiveDir = fullfile(d(1).folder,d(1).name);
fprintf('ARCHIVE_DIR: %s\n', archiveDir);
runs = uwld_load_results(string(archiveDir));
assert(isscalar(runs),'旧档 runs 不唯一');
r = runs{1};
fprintf('wave_seeds: %s\n', mat2str(r.wave_seeds(:).'));
fprintf('aperture_radii_m: %s\n', mat2str(r.aperture_radii_m(:).',10));
fprintf('params: distance=%g fps=%g input_w=%g waist=%g window=%g level=%d\n', r.parameters.distance_m, r.parameters.fps, r.parameters.input_w, r.parameters.waist_m, r.parameters.window_m, r.parameters.subharmonic_levels);
s = uwld_receiver_session(r,1,"medium");
fprintf('s.seed=%d dose=%s level=%d fps=%g input_w=%g\n', s.seed, s.dose, s.level, s.fps, s.input_w);
fprintf('s.radii_m: %s\n', mat2str(s.radii_m(:).',10));
fprintf('s.methods: %s\n', strjoin(cellstr(s.methods(:).'),', '));
fprintf('size_power_w: %s\n', mat2str(size(s.power_w)));
fprintf('included_count: %d / %d\n', nnz(s.included), numel(s.included));
fprintf('included_frame0: %s\n', mat2str(find(s.included).'-1));
fprintf('excluded_frame0: %s\n', mat2str(find(~s.included).'-1));
mi = find(string(s.methods(:))=="previous");
ri = find(abs(s.radii_m(:)-3e-3)<1e-12);
assert(isscalar(mi)&&isscalar(ri));
fprintf('previous_method_index: %d  radius3mm_index: %d\n', mi, ri);
p = squeeze(s.power_w(:,mi,ri));
fprintf('prev3mm_power_uW min/mean/max: %.6f / %.6f / %.6f\n', min(p(s.included))*1e6, mean(p(s.included))*1e6, max(p(s.included))*1e6);
o = s.ook;
fprintf('ook_payload_bits: %d  total_payload_bits: %d\n', o.payload_bits, o.total_payload_bits);
for m=1:numel(s.methods)
    fprintf('legacy_errors(%s): %d\n', s.methods(m), o.total_errors(m));
end
rows = s.rows;
for f = [0 1 43 44]
    sel = rows(rows.frame==f,:);
    fprintf('frame0=%d reasons=%s methods=%s included_method(all)=%d in_window(all)=%d\n', f, ...
        strjoin(unique(string(sel.method_exclusion_reason)).',','), ...
        strjoin(unique(string(sel.method)).',','), all(sel.included_method), all(sel.aperture_in_window));
end
% 缓存会话（去掉大数组，便于后续实验快速重建）
sc = s;
for fn = {'camera_e','camera_axis_m'}
    if isfield(sc,fn{1}), sc = rmfield(sc,fn{1}); end
end
if ~isfolder(fullfile(root,'work')), mkdir(fullfile(root,'work')); end
save(fullfile(root,'work','session_10m.mat'),'sc','archiveDir','-v7.3');
fprintf('RECON_OK\n');
end
