% fx_dev7: failure-path reachability probes on frozen lsb_localize
mkcfg = @(method, config_id, roi) struct('method',string(method),'config_id',string(config_id), ...
    'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06,'roi_radius',roi, ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0, ...
    'fixed_col0',71.5,'fixed_row0',71.5);
cfgM3 = mkcfg("M3","M3_r9",9);
S = 144; [cc, rr] = meshgrid(0:S-1, 0:S-1);
fprintf('--- outside-image spot scan (M3) ---\n');
for off = [-8 -5 -3 -2 -1 -0.5 -0.2 0 144.2 144.5 145 146 148 151]
    img = 12 + 500*exp(-((cc-off).^2)/(2*2^2) - ((rr-71.5).^2)/(2*2^2));
    [pred, diag] = lsb_localize(img, cfgM3);
    fprintf('colc=%7.2f valid=%d reason=%-18s pred=(%9.4f,%8.4f) exit=%d widths=(%.3f,%.3f) roi_cols=[%d %d] clip=%d\n', ...
        off, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px, diag.roi_cols, diag.roi_clipped);
end
fprintf('--- broad-spot saturation scan (M3) ---\n');
for sc = [4 8 15 25 40]
    for amp = [500 50]
        img = 12 + amp*exp(-((cc-71.5).^2)/(2*sc^2) - ((rr-71.5).^2)/(2*sc^2));
        [pred, diag] = lsb_localize(img, cfgM3);
        fprintf('sigma=%3g amp=%3d valid=%d reason=%-18s exit=%d sat=%d widths=(%.3f,%.3f) pred=(%.3f,%.3f)\n', ...
            sc, amp, pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_param_saturated, diag.fit_width_col_px, diag.fit_width_row_px, pred.col0, pred.row0);
    end
end
fprintf('--- corner outside spot ---\n');
for cpair = [-3 -3; -1 -1; 146 146]
    img = 12 + 500*exp(-((cc-cpair(1)).^2)/(2*2^2) - ((rr-cpair(2)).^2)/(2*2^2));
    [pred, diag] = lsb_localize(img, cfgM3);
    fprintf('spot=(%g,%g) valid=%d reason=%-18s pred=(%.4f,%.4f) roi=[%d %d]x[%d %d] exit=%d\n', ...
        cpair(1), cpair(2), pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.roi_rows, diag.roi_cols, diag.fit_exitflag);
end
fprintf('--- tiny iteration budget variants ---\n');
img = 12 + 500*exp(-((cc-71.4).^2)/(2*1.8^2) - ((rr-74.2).^2)/(2*2.6^2));
for mi = [1 2 3 5 10]
    c = cfgM3; c.fit_max_iter = mi; c.fit_max_fun_evals = max(2,mi*2);
    [pred, diag] = lsb_localize(img, c);
    fprintf('max_iter=%d: valid=%d reason=%-18s exit=%d iters=%d evals=%d\n', mi, pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_iterations, diag.fit_fun_evals);
end
