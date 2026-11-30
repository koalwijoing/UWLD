function lsb_recon(root)
% 只读侦察：MAT 结构、x_m 映射、单帧四法试跑与标签对照。
if nargin<1, root = pwd; end
addpath(root,'-begin');
addpath('E:\UWLD','-begin');
ds = 'E:\UWLD\数据集\UWLD-Sim-v0.1';
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
fprintf('MAT_WHOS:\n');
w = whos(mf); for k=1:numel(w), fprintf('  %-18s %-10s %s\n', w(k).name, w(k).class, mat2str(w(k).size)); end
x = mf.x_m; y = mf.y_m; tcr = mf.truth_col_row0; txy = mf.truth_xy_m;
fprintf('x_m: n=%d first=%.9g last=%.9g pitch=%.9g\n', numel(x), x(1), x(end), mean(diff(x)));
fprintf('y_m: n=%d first=%.9g last=%.9g pitch=%.9g\n', numel(y), y(1), y(end), mean(diff(y)));
fprintf('pitch_mm=%.12g  pitch_from_window=%.12g\n', mean(diff(x))*1e3, 24/144);
fprintf('truth_col_row0 size %s; truth_xy_m size %s\n', mat2str(size(tcr)), mat2str(size(txy)));
fprintf('frame1 truth_col_row0=[%.9f %.9f]; xy=[%.12g %.12g]\n', tcr(1,1), tcr(1,2), txy(1,1), txy(1,2));
% 物理(0,0) -> 像素
pitch = mean(diff(x));
c0 = (0-x(1))/pitch; r0 = (y(1)-0)/pitch;
fprintf('physical(0,0) -> col0=%.12f row0=%.12f\n', c0, r0);
% 读 labels 对应帧
L = readtable(fullfile(ds,'labels.csv'),'TextType','string','Encoding','UTF-8');
sel = L(L.level==6 & L.wave_seed==638000,:);
fprintf('labels L6/seed638000 rows=%d; frame1 truth_col0=%.9f row0=%.9f\n', height(sel), sel.truth_col0(1), sel.truth_row0(1));
% 单帧试跑
img = double(mf.camera_e(:,:,1,2));  % frame1, medium
cfg = struct('method','M1','config_id','M1_default','border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06, ...
    'roi_radius',6,'fit_max_iter',200,'fit_max_fun_evals',400,'fit_width_init_px',2,'fit_abs_param_limit',8);
[p1,d1] = lsb_localize(img,cfg);
cfg.method='M2'; cfg.config_id='M2_f06';
[p2,d2] = lsb_localize(img,cfg);
cfg.method='M3'; cfg.config_id='M3_r6';
t0=tic; [p3,d3] = lsb_localize(img,cfg); tm=toc(t0)*1000;
fprintf('M1 valid=%d col0=%.6f row0=%.6f err_px=%.6f bg=%.6f sd=%.6f peak=%.6f thr=%.6f full=(%.3f,%.3f)\n', ...
    p1.valid, p1.col0, p1.row0, hypot(p1.col0-sel.truth_col0(1),p1.row0-sel.truth_row0(1)), d1.background_e, d1.border_noise_sd_e, d1.peak_e, d1.threshold_e, d1.full_col0, d1.full_row0);
fprintf('M2 valid=%d col0=%.6f row0=%.6f err_px=%.6f\n', p2.valid, p2.col0, p2.row0, hypot(p2.col0-sel.truth_col0(1),p2.row0-sel.truth_row0(1)));
fprintf('M3 valid=%d col0=%.6f row0=%.6f err_px=%.6f exit=%d fun=%d iter=%d A=%.3f sx=%.3f sy=%.3f t=%.3f ms\n', ...
    p3.valid, p3.col0, p3.row0, hypot(p3.col0-sel.truth_col0(1),p3.row0-sel.truth_row0(1)), d3.fit_exitflag, d3.fit_fun_evals, d3.fit_iterations, d3.fit_amplitude_e, d3.fit_width_col_px, d3.fit_width_row_px, tm);
% 各剂量同帧
for d=1:3
  img = double(mf.camera_e(:,:,1,d));
  cfg.method='M1'; [pa,da]=lsb_localize(img,cfg);
  cfg.method='M3'; [pb,db]=lsb_localize(img,cfg);
  fprintf('dose%d: M1 valid=%d err=%.4f | M3 valid=%d err=%.4f peak=%.4g thr=%.4g bg=%.6g\n', d, pa.valid, hypot(pa.col0-sel.truth_col0(1),pa.row0-sel.truth_row0(1)), pb.valid, hypot(pb.col0-sel.truth_col0(1),pb.row0-sel.truth_row0(1)), da.peak_e, da.threshold_e, da.background_e);
end
fprintf('RECON_OK\n');
end
