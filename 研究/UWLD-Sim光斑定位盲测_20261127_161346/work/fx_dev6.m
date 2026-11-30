% fx_dev6: compatibility probe with production uwld_localize
mkcfg = @(method, config_id, roi) struct('method',string(method),'config_id',string(config_id), ...
    'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06,'roi_radius',roi, ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0, ...
    'fixed_col0',71.5,'fixed_row0',71.5);
cfgM1 = mkcfg("M1","M1_default",9);
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
pitch = m.sequence_info.pixel_pitch_m;
x = m.x_m;
xgrid = ((1:S)-72.5)*pitch;
fprintf('max|xgrid - x_m| = %.3g\n', max(abs(xgrid-x)));
fprintf('pitch=%.15g  pitch*6=%.15g\n', pitch, pitch*6);
makeS = @(colc, rowc, sc, sr, amp) max(amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2)), 0);

cases = struct('name',{},'img',{},'truth',{});
% 1 center-like spot
cases(1).name = 'synth_center'; cases(1).img = makeS(68.3,74.6,2.1,2.4,9.7e-7); cases(1).truth = [68.3 74.6];
% 2 offcenter medium-power spot
cases(2).name = 'synth_offcenter'; cases(2).img = makeS(50.7,90.2,1.9,2.6,9.7e-6); cases(2).truth = [50.7 90.2];
% 3 stress background (artificial large static background to exercise noise-threshold branch)
bgstress = 2e-8 + 8e-10*cc + 6e-10*rr;
cases(3).name = 'synth_stressbg'; cases(3).img = makeS(68.3,74.6,2.1,2.4,9.7e-7) + bgstress; cases(3).truth = [NaN NaN];
% 4 below-threshold spot on stress background
cases(4).name = 'synth_below_thr'; cases(4).img = makeS(68.3,74.6,2.1,2.4,2.0e-8) + bgstress; cases(4).truth = [NaN NaN];
% 5 real train clean_w frame
cw = m.clean_w;
cases(5).name = 'train_clean_w_f001'; cases(5).img = cw(:,:,1); cases(5).truth = m.truth_col_row0(1,:);
cases(6).name = 'train_clean_w_f050'; cases(6).img = cw(:,:,50); cases(6).truth = m.truth_col_row0(50,:);

doses = ["high","medium","low"];
for i = 1:numel(cases)
    imgw = cases(i).img;
    fprintf('CASE %s: min=%.3g max=%.3g any_neg=%d\n', cases(i).name, min(imgw(:)), max(imgw(:)), any(imgw(:)<0));
    for j = 1:numel(doses)
        cfgProd = struct('noise_enabled',false,'dose',doses(j));
        out = uwld_localize(imgw, x, cfgProd, 1);
        est = out.estimates_m(2,:);
        % production truth in pixel coords
        tcol = out.truth_m(1)/pitch + 71.5; trow = out.truth_m(2)/pitch + 71.5;
        tcol_lab = cases(i).truth(1); trow_lab = cases(i).truth(2);
        prodValid = all(isfinite(est));
        if prodValid
            colP = est(1)/pitch + 71.5; rowP = est(2)/pitch + 71.5;
            errP = hypot(colP - tcol, rowP - trow);
        else
            colP = NaN; rowP = NaN; errP = NaN;
        end
        [p1,d1] = lsb_localize(out.image_e, cfgM1);
        [p1s,d1s] = lsb_localize(double(single(out.image_e)), cfgM1);
        % image_e exactness
        if isfield(out,'gain_e_per_w'), g = out.gain_e_per_w; else, g = 5e9; end
        % out has no gain field for this version? check
        fprintf('  %s/%s: prodValid=%d lsbValid=%d dcol=%.3e drow=%.3e dBG=%.3e dSD=%.3e dTHR=%.3e | single: valid=%d dcol=%.3e drow=%.3e dTHR=%.3e | truthPix=(%.9f,%.9f) truthKnown=(%.9f,%.9f) errP=%.9f\n', ...
            cases(i).name, doses(j), prodValid, p1.valid, p1.col0-colP, p1.row0-rowP, d1.background_e-out.background_e, d1.border_noise_sd_e-out.border_noise_sd_e, d1.threshold_e-out.threshold_e, ...
            p1s.valid, p1s.col0-p1.col0, p1s.row0-p1.row0, d1s.threshold_e-d1.threshold_e, tcol, trow, tcol_lab, trow_lab, errP);
        if j == 1
            fprintf('    prod bg=%.9f sd=%.9f thr=%.9f peak? | lsb bg=%.9f sd=%.9f thr=%.9f | out.error_px(2)=%.9f\n', ...
                out.background_e, out.border_noise_sd_e, out.threshold_e, d1.background_e, d1.border_noise_sd_e, d1.threshold_e, out.error_px(2));
        end
    end
end
fprintf('out fields: '); disp(fieldnames(out)');
