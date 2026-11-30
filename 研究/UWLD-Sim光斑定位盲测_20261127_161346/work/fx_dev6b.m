% fx_dev6b: compatibility probe with production uwld_localize
mkcfg = @(method, config_id, roi) struct('method',string(method),'config_id',string(config_id), ...
    'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06,'roi_radius',roi, ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0, ...
    'fixed_col0',71.5,'fixed_row0',71.5);
cfgM1 = mkcfg("M1","M1_default",9);
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
si = m.sequence_info;
pitch = si.pixel_pitch_m;
x = m.x_m;
xgrid = ((1:S)-72.5)*pitch;
fprintf('max|xgrid - x_m| = %.3g, pitch=%.15g\n', max(abs(xgrid-x)), pitch);
makeS = @(colc, rowc, sc, sr, amp) max(amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2)), 0);

caseNames = {'synth_center','synth_offcenter','synth_stressbg','synth_below_thr','train_clean_w_f001','train_clean_w_f050'};
imgs = cell(1,6); truths = NaN(6,2);
imgs{1} = makeS(68.3,74.6,2.1,2.4,9.7e-7); truths(1,:) = [68.3 74.6];
imgs{2} = makeS(50.7,90.2,1.9,2.6,9.7e-6); truths(2,:) = [50.7 90.2];
bgstress = 2e-8 + 8e-10*cc + 6e-10*rr;
imgs{3} = makeS(68.3,74.6,2.1,2.4,9.7e-7) + bgstress;
imgs{4} = makeS(68.3,74.6,2.1,2.4,2.0e-8) + bgstress;
cw = m.clean_w;
imgs{5} = cw(:,:,1); truths(5,:) = m.truth_col_row0(1,:);
imgs{6} = cw(:,:,50); truths(6,:) = m.truth_col_row0(50,:);

doses = ["high","medium","low"];
for i = 1:6
    imgw = imgs{i};
    fprintf('CASE %s: min=%.3g max=%.3g neg=%d\n', caseNames{i}, min(imgw(:)), max(imgw(:)), any(imgw(:)<0));
    for j = 1:3
        cfgProd = struct('noise_enabled',false,'dose',doses(j));
        out = uwld_localize(imgw, x, cfgProd, 1);
        est = out.estimates_m(2,:);
        tcol = out.truth_m(1)/pitch + 71.5; trow = out.truth_m(2)/pitch + 71.5;
        prodValid = all(isfinite(est));
        if prodValid
            colP = est(1)/pitch + 71.5; rowP = est(2)/pitch + 71.5;
            errP = hypot(colP-tcol,rowP-trow);
        else
            colP = NaN; rowP = NaN; errP = NaN;
        end
        [p1,d1] = lsb_localize(out.image_e, cfgM1);
        [p1s,d1s] = lsb_localize(double(single(out.image_e)), cfgM1);
        fprintf('  %s: prodValid=%d lsbValid=%d dcol=%.3e drow=%.3e dBG=%.3e dSD=%.3e dTHR=%.3e | single_valid=%d sdcol=%.3e sdrow=%.3e sdTHR=%.3e | truthPix=(%.9f,%.9f) known=(%.9f,%.9f) errP=%.9f\n', ...
            doses(j), prodValid, p1.valid, p1.col0-colP, p1.row0-rowP, d1.background_e-out.background_e, d1.border_noise_sd_e-out.border_noise_sd_e, d1.threshold_e-out.threshold_e, ...
            p1s.valid, p1s.col0-p1.col0, p1s.row0-p1.row0, d1s.threshold_e-d1.threshold_e, tcol, trow, truths(i,1), truths(i,2), errP);
        if j == 1
            fprintf('    prod bg=%.9f sd=%.9f thr=%.9f | lsb bg=%.9f sd=%.9f thr=%.9f | out.error_px(2)=%.9f\n', ...
                out.background_e, out.border_noise_sd_e, out.threshold_e, d1.background_e, d1.border_noise_sd_e, d1.threshold_e, out.error_px(2));
            fprintf('    out fields: %s\n', strjoin(fieldnames(out)', ','));
        end
    end
end
