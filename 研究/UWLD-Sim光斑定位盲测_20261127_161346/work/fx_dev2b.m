% fx_dev2b
cfgM1 = struct('method',"M1",'config_id',"M1_base",'border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'roi_radius',9,'fit_max_iter',200,'fit_max_fun_evals',800, ...
    'fit_width_init_px',2.0,'fit_abs_param_limit',6.0,'fixed_col0',71.5,'fixed_row0',71.5);
cfgM2 = cfgM1; cfgM2.method = "M2"; cfgM2.config_id = "M2_base";
cfgM3 = cfgM1; cfgM3.method = "M3"; cfgM3.config_id = "M3_base";
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
makeSynth = @(colc, rowc, sc, sr, amp, bg) bg + amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2));

img = makeSynth(71.5, 71.5, 2.0, 2.0, 500, 12);
for lim = [0.2 0.1 0.06 0.05 0.04]
    cfgT = cfgM3; cfgT.fit_abs_param_limit = lim;
    [pred, diag] = lsb_localize(img, cfgT);
    fprintf('tight lim=%.3f: valid=%d reason=%s exit=%d widths=(%.6f,%.6f)\n', lim, pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px);
end
fprintf('--- wide/outside scan ---\n');
reasons = {};
for sc = [2.0 4.0 8.0 12.0]
    for off = [-30 -20 -12 -8 -5 -3 -1]
        img = makeSynth(off, 71.5, sc, sc, 500, 12);
        [pred, diag] = lsb_localize(img, cfgM3);
        reasons{end+1,1} = char(pred.failure_reason);
        fprintf('sc=%4.1f colc=%6.1f valid=%d reason=%-18s pred=(%8.3f,%7.3f) clip=%d roiCols=[%d %d] exit=%d widths=(%.2f,%.2f)\n', ...
            sc, off, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.roi_clipped, diag.roi_cols(1), diag.roi_cols(2), diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px);
    end
end
fprintf('reasons seen: %s\n', strjoin(unique(reasons), ', '));

fprintf('--- dark field 100 frames ---\n');
stream = RandStream('mrg32k3a','Seed',650671);
names = {'M1','M2','M3'};
cfgs = {cfgM1, cfgM2, cfgM3};
counts = zeros(1,3);
failCells = cell(1,3);
for k = 1:3
    failCells{k} = strings(0,1);
end
for f = 1:100
    img = 12 + 4*randn(stream,S,S);
    for k = 1:3
        [pred, diag] = lsb_localize(img, cfgs{k});
        if pred.valid
            counts(k) = counts(k) + 1;
        else
            failCells{k}(end+1,1) = pred.failure_reason;
        end
        if f <= 3
            fprintf('f%d %s valid=%d thr=%.3f bg=%.3f sd=%.3f\n', f, names{k}, pred.valid, diag.threshold_e, diag.background_e, diag.border_noise_sd_e);
        end
    end
end
for k = 1:3
    fprintf('%s dark false alarms = %d/100\n', names{k}, counts(k));
    if ~isempty(failCells{k})
        fprintf('   fail reasons: %s\n', strjoin(unique(failCells{k}), ', '));
    end
end

fprintf('--- compatibility ---\n');
pitch = 1/6000;
x = ((1:144)-72.5)*pitch;
mv = matfile('E:/UWLD/数据集/UWLD-Sim-v0.1/sequences/L6_seed638000.mat');
cw = mv.clean_w;
specNames = {'synth_center','synth_medium','synth_stressbg','train_clean_w_f001'};
specImgs = {makeSynth(68.3, 74.6, 2.1, 2.4, 9.7e-7, 0), ...
    makeSynth(50.7, 90.2, 1.9, 2.6, 9.7e-6, 0), ...
    makeSynth(68.3, 74.6, 2.1, 2.4, 9.7e-7, 0) + 4e-8 + 2.5e-9*(cc-71.5) + 1.5e-9*(rr-71.5), ...
    cw(:,:,1)};
doses = ["high","medium","low"];
for i = 1:numel(specNames)
    for j = 1:3
        cfgProd = struct('noise_enabled',false,'dose',doses(j));
        out = uwld_localize(specImgs{i}, x, cfgProd, 1);
        est = out.estimates_m(2,:);
        colP = est(1)/pitch + 71.5; rowP = est(2)/pitch + 71.5;
        [p1, d1] = lsb_localize(out.image_e, cfgM1);
        [p1s, d1s] = lsb_localize(double(single(out.image_e)), cfgM1);
        fprintf('%s/%s: prod_valid=%d lsb_valid=%d dcol=%.3e drow=%.3e dBG=%.3e dTHR=%.3e single_dcol=%.3e single_drow=%.3e single_dTHR=%.3e single_valid=%d\n', ...
            specNames{i}, doses(j), all(isfinite(est)), p1.valid, p1.col0-colP, p1.row0-rowP, d1.background_e-out.background_e, d1.threshold_e-out.threshold_e, ...
            p1s.col0-p1.col0, p1s.row0-p1.row0, d1s.threshold_e-d1.threshold_e, p1s.valid);
        if i == 1 && j == 1
            fprintf('   prod bg=%.9f thr=%.9f sd=%.9f | lsb bg=%.9f thr=%.9f sd=%.9f\n', out.background_e, out.threshold_e, out.border_noise_sd_e, d1.background_e, d1.threshold_e, d1.border_noise_sd_e);
            fprintf('   out.truth_m=(%.12g,%.12g) out.error_px(2)=%.9f ; my err from synth truth=%.9f\n', out.truth_m(1), out.truth_m(2), out.error_px(2), hypot(p1.col0-68.3, p1.row0-74.6));
        end
    end
end
