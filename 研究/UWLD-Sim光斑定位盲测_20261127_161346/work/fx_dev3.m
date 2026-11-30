S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
img = 12 + 500*exp(-((cc-71.5).^2)/(2*2^2) - ((rr-71.5).^2)/(2*2^2));
positive = max(img - 12, 0);
[mx, idx] = max(positive(:));
[rp, cp] = ind2sub([S S], idx);
fprintf('peak value=%.9f at 1-based (row=%d,col=%d)\n', mx, rp, cp);
fprintf('tied peak check: values around: '); disp(positive(71:73,71:73));
cfgM3 = struct('method',"M3",'config_id',"dbg",'border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'roi_radius',9,'fit_max_iter',200,'fit_max_fun_evals',800, ...
    'fit_width_init_px',2.0,'fit_abs_param_limit',6.0,'fixed_col0',71.5,'fixed_row0',71.5);
for lim = [6 0.2 0.1 0.06 0.052 0.05 0.049 0.04 0.035 0.032]
    c = cfgM3; c.fit_abs_param_limit = lim;
    [pred, diag] = lsb_localize(img, c);
    fprintf('lim=%.6f valid=%d reason=%-18s pred=(%.9f,%.9f) exit=%d A=%.6f w=(%.9f,%.9f)\n', ...
        lim, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.fit_exitflag, diag.fit_amplitude_e, diag.fit_width_col_px, diag.fit_width_row_px);
end
% same with center at quarter-pixel offset to check p2 magnitude scaling
for off = [0 0.1 0.25 0.4 0.49]
    img2 = 12 + 500*exp(-((cc-(71+off)).^2)/(2*2^2) - ((rr-71.5).^2)/(2*2^2));
    c = cfgM3; c.fit_abs_param_limit = 0.05;
    [pred, diag] = lsb_localize(img2, c);
    fprintf('off=%.2f lim=0.05 valid=%d reason=%-18s pred=(%.9f,%.9f) exit=%d\n', off, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.fit_exitflag);
end
