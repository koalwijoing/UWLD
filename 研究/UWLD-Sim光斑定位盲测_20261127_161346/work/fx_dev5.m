% fx_dev5: probe frozen lsb_localize behaviour (hash C901CF...)
proto = jsondecode(fileread('frozen_protocol.json'));
fprintf('frozen lsb hash=%s\n', proto.code.lsb_localize_m);
mkcfg = @(method, config_id, roi) struct('method',string(method),'config_id',string(config_id), ...
    'border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06,'roi_radius',roi, ...
    'fit_max_iter',400,'fit_max_fun_evals',900,'fit_width_init_px',0,'fit_abs_param_limit',0, ...
    'fixed_col0',71.5,'fixed_row0',71.5);
cfgM1 = mkcfg("M1","M1_default",9);
cfgM2 = mkcfg("M2","M2_f06",9);
cfgM3 = mkcfg("M3","M3_r9",9);
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
makeSynth = @(colc, rowc, sc, sr, amp, bg) bg + amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2));

% axis gauss
truthList = [37.4 91.7; 40.2 30.4; 120.8 30.4; 40.2 110.6; 120.8 110.6];
stream = RandStream('mrg32k3a','Seed',650671);
fprintf('--- axis gauss frozen ---\n');
for i = 1:size(truthList,1)
    colc = truthList(i,1); rowc = truthList(i,2);
    clean = makeSynth(colc,rowc,1.8,2.6,500,12);
    noisy = clean + 4*randn(stream,S,S);
    for kind = 1:2
        if kind==1, img = clean; else, img = noisy; end
        for k = 1:3
            cfgs = {cfgM1,cfgM2,cfgM3}; c = cfgs{k};
            [pred,diag] = lsb_localize(img,c);
            fprintf('%s truth=(%.2f,%.2f) valid=%d pred=(%.9f,%.9f) dx=%.6f dy=%.6f bg=%.4f sd=%.4f thr=%.4f peak=%.2f reason=%s\n', ...
                c.method, colc,rowc,pred.valid,pred.col0,pred.row0,pred.col0-colc,pred.row0-rowc,diag.background_e,diag.border_noise_sd_e,diag.threshold_e,diag.peak_e,pred.failure_reason);
            if c.method=="M3"
                fprintf('    M3 widths=(%.6f,%.6f) init=(%.3f,%.3f) exit=%d evals=%d iters=%d roiClip=%d\n', diag.fit_width_col_px,diag.fit_width_row_px,diag.fit_init_width_col_px,diag.fit_init_width_row_px,diag.fit_exitflag,diag.fit_fun_evals,diag.fit_iterations,diag.roi_clipped);
            end
        end
    end
end
% spike conversion
fprintf('--- spike conversion ---\n');
spikes = [5 9; 120 140; 1 1; 144 144];
for i = 1:size(spikes,1)
    r1 = spikes(i,1); c1 = spikes(i,2);
    img = zeros(S,S); img(r1,c1) = 100;
    [pred,diag] = lsb_localize(img,cfgM1);
    fprintf('spike 1based(row=%d,col=%d) valid=%d pred_col0=%.12f pred_row0=%.12f expect=(%.1f,%.1f) err=%.3g\n', r1,c1,pred.valid,pred.col0,pred.row0,c1-1,r1-1,hypot(pred.col0-(c1-1),pred.row0-(r1-1)));
end
% constant images
fprintf('--- constant images ---\n');
for bg = [0 12]
    img = bg*ones(S,S);
    for k = 1:3
        cfgs = {cfgM1,cfgM2,cfgM3}; c = cfgs{k};
        [pred,diag] = lsb_localize(img,c);
        fprintf('const %d %s valid=%d reason=%s thr=%.6g peak=%.6g bg=%.6g sd=%.6g\n', bg, c.method, pred.valid, pred.failure_reason, diag.threshold_e, diag.peak_e, diag.background_e, diag.border_noise_sd_e);
    end
end
% forced nonconvergence
fprintf('--- forced nonconvergence ---\n');
img = makeSynth(71.4,74.2,1.8,2.6,500,12);
cfgBad = cfgM3; cfgBad.fit_max_iter=1; cfgBad.fit_max_fun_evals=2;
[pred,diag] = lsb_localize(img,cfgBad);
fprintf('forced: valid=%d reason=%s exit=%d evals=%d iters=%d\n', pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_fun_evals, diag.fit_iterations);
% edge / ROI clipped
fprintf('--- edge roi clipped ---\n');
edges = [2.3 71.5; 141.7 71.5; 71.5 2.3; 71.5 141.7; 2.3 2.3; 141.7 141.7; 3.3 20.7];
for i = 1:size(edges,1)
    colc = edges(i,1); rowc = edges(i,2);
    img = makeSynth(colc,rowc,2.0,2.0,500,12);
    [pred,diag] = lsb_localize(img,cfgM3);
    fprintf('edge col=%.1f row=%.1f valid=%d reason=%-18s pred=(%.4f,%.4f) err=%.4f clip=%d roi=[%d %d]x[%d %d] exit=%d widths=(%.2f,%.2f)\n', ...
        colc,rowc,pred.valid,pred.failure_reason,pred.col0,pred.row0,hypot(pred.col0-colc,pred.row0-rowc),diag.roi_clipped,diag.roi_rows,diag.roi_cols,diag.fit_exitflag,diag.fit_width_col_px,diag.fit_width_row_px);
end
% dark field
fprintf('--- dark field frozen ---\n');
stream2 = RandStream('mrg32k3a','Seed',650671);
counts = zeros(1,3); res = cell(1,3);
for k=1:3, res{k} = strings(0,1); end
tM3 = 0;
for f = 1:100
    img = 12 + 4*randn(stream2,S,S);
    for k = 1:3
        cfgs = {cfgM1,cfgM2,cfgM3}; c = cfgs{k};
        t0 = tic; [pred,diag] = lsb_localize(img,c); dt = toc(t0);
        if k==3, tM3 = tM3 + dt; end
        if pred.valid
            counts(k) = counts(k)+1;
        else
            res{k}(end+1,1) = pred.failure_reason;
        end
    end
end
for k=1:3
    names = {'M1','M2','M3'};
    fprintf('%s dark false alarms=%d/100 reasons=%s\n', names{k}, counts(k), strjoin(unique(res{k}),', '));
end
fprintf('M3 dark field mean dt=%.4f s/frame\n', tM3/100);
