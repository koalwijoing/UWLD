function rows = rnv_measure_methods(s, methods, radius_m, noise_rms_a, receive_seed, cal, meta)
%RNV_MEASURE_METHODS 单个（光场、接收方法、孔径、噪声档、接收种子）的 LDPC 回放测量行。
% 输入 s 为 uwld_receiver_session 输出；按 s.methods / s.radii_m 索引取功率切片，
% 以 cal 显式覆盖接收机参数调用 uwld_replay_ook_ldpc（DVB-S2 LDPC 1/2，软判决）。
% 同一 receive_seed 下各噪声档共享发射比特与单位正态噪声样本，仅噪声 RMS 改变。
% 输出 rows 为 struct 数组，字段顺序即 CSV 列顺序。
arguments
    s struct
    methods (1,:) string
    radius_m (1,1) double
    noise_rms_a (1,1) double
    receive_seed (1,1) double
    cal struct
    meta struct = struct()
end
methods = string(methods(:)).';
F = numel(s.frame0);
nRadius = numel(s.radii_m);
P = reshape(s.power_w, F, [], nRadius);
mi = zeros(1,numel(methods));
for k = 1:numel(methods)
    hit = find(string(s.methods(:)).'==methods(k));
    assert(isscalar(hit), '接收方法 %s 不在会话中。', methods(k));
    mi(k) = hit;
end
ri = find(abs(s.radii_m(:).'-radius_m) < 1e-12);
assert(isscalar(ri), '接收孔径半径 %g m 不在会话中。', radius_m);
pw = reshape(P(:,mi,ri), F, numel(methods), 1);
o = uwld_replay_ook_ldpc(pw, s.frame0, receive_seed, s.included, s.fps, s.input_w, '1/2', cal);
cfg = o.config;
inc = logical(s.included(:));
sigma = cfg.decision_noise_rms_a;
R = cfg.responsivity_a_w; eta = cfg.coupling;
calSource = "";
if isfield(cal,'source'), calSource = string(cal.source); end

rows = struct([]);
for k = 1:numel(methods)
    method = methods(k);
    sel = s.rows(string(s.rows.method)==method & abs(s.rows.radius_m-radius_m)<1e-12, :);
    assert(height(sel)==F && isequal(sel.frame(:), double(s.frame0(:))), ...
        '逐帧记录与归档帧号不一致：%s。', method);
    reasons = string(sel.method_exclusion_reason(:));
    excluded = ~inc;
    lost = strcmp(reasons,"aperture_outside_window") | strcmp(reasons,"invalid_command");
    p = pw(:,k,1);
    pin = p(inc);
    row = struct();
    row.case_id = string(meta.case_id);
    row.case_group = string(meta.case_group);
    row.protocol_id = string(meta.protocol_id);
    row.light_field = string(meta.light_field);
    row.distance_m = double(meta.distance_m);
    row.wave_seed = double(s.seed);
    row.receive_seed = double(receive_seed);
    row.bit_noise_seed = double(cfg.bit_noise_seed);
    row.rng_algorithm = string(cfg.rng_algorithm);
    row.method = method;
    row.method_index = double(mi(k));
    row.radius_m = radius_m;
    row.radius_index = double(ri);
    row.fps = double(s.fps);
    row.noise_rms_uA = noise_rms_a*1e6;
    row.calibration_source = calSource;
    row.responsivity_a_w = R;
    row.coupling = eta;
    row.ldpc_rate = string(cfg.ldpc_rate);
    row.ldpc_n = double(cfg.ldpc_n);
    row.ldpc_k = double(cfg.ldpc_k);
    row.frames_included = nnz(inc);
    row.frames_excluded = nnz(~inc);
    row.warmup_frames = nnz(excluded & strcmp(reasons,"warmup"));
    row.aperture_outside_frames = nnz(excluded & strcmp(reasons,"aperture_outside_window"));
    row.lost_tracking_frames = nnz(excluded & lost);
    row.other_excluded_frames = nnz(excluded & ~strcmp(reasons,"warmup") & ~lost);
    row.excluded_frame0 = strjoin(string(find(excluded).'-1), ";");
    row.power_min_uW = min(pin)*1e6;
    row.power_mean_uW = mean(pin)*1e6;
    row.power_max_uW = max(pin)*1e6;
    row.payload_bits_per_frame = double(cfg.slot_bits);
    row.coded_bits = double(cfg.coded_bits);
    row.codewords = double(cfg.codewords);
    row.info_bits = double(cfg.info_bits);
    row.info_rate_bps = double(o.info_rate_bps);
    row.hard_errors_uncoded = double(o.total_errors_uncoded(k,1));
    row.ber_hard_uncoded = row.hard_errors_uncoded / row.coded_bits;
    row.ldpc_errors = double(o.total_errors_ldpc(k,1));
    row.ber_ldpc_info = row.ldpc_errors / row.info_bits;
    row.failed_codewords = double(o.codeword_failures(k,1));
    row.failed_fraction = row.failed_codewords / row.codewords;
    row.ideal_ber_weighted = mean(0.5*erfc((R*eta)*pin/(2*sqrt(2)*sigma)));
    row.threshold_uW = (2*sqrt(2)*sigma/(R*eta))*1e6;
    row.notes = string(meta.notes);
    if isempty(rows), rows = row; else, rows(end+1) = row; end %#ok<AGROW>
end
end