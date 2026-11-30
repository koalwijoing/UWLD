function lsb_fit_probe(root)
if nargin<1, root=pwd; end
addpath(root,'-begin'); addpath('E:\UWLD','-begin');
ds='E:\UWLD\数据集\UWLD-Sim-v0.1';
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
% 工具箱
v = ver; names = string({v.Name});
fprintf('OPT_TOOLBOX: %d\n', any(contains(names,'Optimization')));
fprintf('TOOLBOXES: %s\n', strjoin(names,', '));
frames = [1 2 3 10 50]; doses = 1:3;
cfg = struct('border_pixels',8,'noise_sd_factor',4,'peak_fraction',0.06, ...
    'roi_radius',6,'fit_width_init_px',2,'fit_abs_param_limit',8);
for variant = ["current","iter400","separable","separable_moment"]
  okCount = 0; errs = []; tms = [];
  for d = doses
    for f = frames
      img = double(mf.camera_e(:,:,f,d));
      t0 = tic;
      [pred,diag] = fit_variant(img,cfg,variant);
      tm = toc(t0)*1000; tms(end+1) = tm; %#ok<AGROW>
      if pred.valid, okCount=okCount+1; errs(end+1)=hypot(pred.col0-71.5,pred.row0-71.5); end %#ok<AGROW>
      if d==2 && f==1
        fprintf('  [%s] f=%d d=%d valid=%d exit=%d fun=%d iter=%d A=%.2f sx=%.3f sy=%.3f saturated=%d reason=%s t=%.1fms\n', ...
          variant,f,d,pred.valid,diag.fit_exitflag,diag.fit_fun_evals,diag.fit_iterations,diag.fit_amplitude_e,diag.fit_width_col_px,diag.fit_width_row_px,diag.fit_param_saturated,pred.failure_reason,tm);
      end
    end
  end
  % 重复计时（稳态）
  img = double(mf.camera_e(:,:,1,2));
  t0=tic; for k=1:10, [~,~]=fit_variant(img,cfg,variant); end; tm10=toc(t0)*1000/10;
  fprintf('VARIANT %-16s ok=%d/%d median_t=%.2fms steady_t=%.2fms\n', variant, okCount, numel(frames)*numel(doses), median(tms), tm10);
end
fprintf('PROBE_OK\n');
end

function [pred,diag] = fit_variant(img,cfg,variant)
% 复制 lsb_localize 的预处理，仅替换 M3 拟合策略做对比。
n = size(img,1);
band = cfg.border_pixels;
inside = false(n); inside((band+1):(n-band),(band+1):(n-band)) = true;
border = img(~inside); background = median(border); robustSd = 1.4826*median(abs(border-background));
positive = max(img-background,0);
rm = positive.'; [peak,idx] = max(rm(:)); [pc,pr] = ind2sub(size(rm),idx);
threshold = max(cfg.noise_sd_factor*robustSd, cfg.peak_fraction*peak);
diag = struct('fit_exitflag',NaN,'fit_fun_evals',NaN,'fit_iterations',NaN, ...
    'fit_amplitude_e',NaN,'fit_width_col_px',NaN,'fit_width_row_px',NaN,'fit_param_saturated',false);
pred = struct('valid',false,'col0',NaN,'row0',NaN,'failure_reason',"",'method',"M3",'config_id',string(variant));
if ~(peak>threshold), pred.failure_reason="peak_below_threshold"; return; end
rIn = cfg.roi_radius; r0=max(1,pr-rIn); r1=min(n,pr+rIn); c0=max(1,pc-rIn); c1=min(n,pc+rIn);
roi = img(r0:r1,c0:c1); [h,w] = size(roi);
if h<3 || w<3, pred.failure_reason="roi_too_small"; return; end
data = double(roi); pos = data-background; [~,ix]=max(pos(:)); [rp,cp]=ind2sub([h w],ix);
[cc,rr] = meshgrid(1:w,1:h);
A0 = max(pos(ix),eps); s0 = cfg.fit_width_init_px;
if any(variant==["separable","separable_moment"]) && strcmp(variant,"separable_moment")
  % 用 ROI 内扣背景正值二阶矩估初值宽度
  m = sum(pos(:)); if m>0
    sx0 = sqrt(sum(pos(:).*(cc(:)-cp).^2)/m); sy0 = sqrt(sum(pos(:).*(rr(:)-rp).^2)/m);
    s0 = min(max([sx0 sy0]*1.0,0.8),min(w,h)/3);
  end
elseif variant=="separable"
  s0 = 2;
end
lim = cfg.fit_abs_param_limit;
switch variant
  case "current"
    opts = optimset('Display','off','MaxIter',200,'MaxFunEvals',400,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out] = fminsearch(@(p) sse5(p,data,cc,rr,background,A0,cp,rp,s0,w,h), zeros(1,5), opts);
    [A,c,r,sx,sy] = unpack5(p,A0,cp,rp,s0,w,h);
  case "iter400"
    opts = optimset('Display','off','MaxIter',500,'MaxFunEvals',1200,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out] = fminsearch(@(p) sse5(p,data,cc,rr,background,A0,cp,rp,s0,w,h), zeros(1,5), opts);
    [A,c,r,sx,sy] = unpack5(p,A0,cp,rp,s0,w,h);
  case {"separable","separable_moment"}
    opts = optimset('Display','off','MaxIter',300,'MaxFunEvals',600,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out] = fminsearch(@(p) sse4(p,data,cc,rr,background,cp,rp,s0,w,h), zeros(1,4), opts);
    [A,c,r,sx,sy] = unpack4(p,data,cc,rr,background,cp,rp,s0,w,h);
end
diag.fit_exitflag=ef; diag.fit_fun_evals=out.funcCount; diag.fit_iterations=out.iterations;
diag.fit_amplitude_e=A; diag.fit_width_col_px=sx; diag.fit_width_row_px=sy;
if ef<=0, pred.failure_reason="fit_not_converged"; return; end
if any(~isfinite([A c r sx sy])) || ~(A>0), pred.failure_reason="fit_not_converged"; return; end
if max(abs(p))>=lim, diag.fit_param_saturated=true; pred.failure_reason="invalid_parameters"; return; end
if sx<0.5||sy<0.5||sx>=w||sy>=h, pred.failure_reason="invalid_parameters"; return; end
if c<0.5||c>w+0.5||r<0.5||r>h+0.5, pred.failure_reason="invalid_center"; return; end
pred.col0 = c0 + c - 2; pred.row0 = r0 + r - 2;
if pred.col0<0||pred.col0>n-1||pred.row0<0||pred.row0>n-1, pred.failure_reason="invalid_center"; return; end
pred.valid = true; pred.failure_reason="";
end

function sse = sse5(p,data,cc,rr,bg,A0,c0,r0,s0,w,h)
[A,c,r,sx,sy] = unpack5(p,A0,c0,r0,s0,w,h);
model = bg + A*exp(-((cc-c).^2)/(2*sx^2)-((rr-r).^2)/(2*sy^2));
res = data(:)-model(:); sse = sum(res.^2); if ~isfinite(sse), sse=1e300; end
end
function [A,c,r,sx,sy] = unpack5(p,A0,c0,r0,s0,w,h)
A=A0*exp(p(1)); c=c0+0.5*w*tanh(p(2)); r=r0+0.5*h*tanh(p(3)); sx=s0*exp(p(4)); sy=s0*exp(p(5));
end
function sse = sse4(p,data,cc,rr,bg,c0,r0,s0,w,h)
[c,r,sx,sy] = unpack4center(p,c0,r0,s0,w,h);
wgt = exp(-((cc-c).^2)/(2*sx^2)-((rr-r).^2)/(2*sy^2));
d = data - bg;
B = sum(wgt(:).*d(:)); W2 = sum(wgt(:).^2);
A = max(B/max(W2,eps),0);
res = d(:) - A*wgt(:); sse = sum(res.^2); if ~isfinite(sse), sse=1e300; end
end
function [A,c,r,sx,sy] = unpack4(p,data,cc,rr,bg,c0,r0,s0,w,h)
[c,r,sx,sy] = unpack4center(p,c0,r0,s0,w,h);
wgt = exp(-((cc-c).^2)/(2*sx^2)-((rr-r).^2)/(2*sy^2));
d = data-bg; B = sum(wgt(:).*d(:)); W2 = sum(wgt(:).^2); A = max(B/max(W2,eps),0);
end
function [c,r,sx,sy] = unpack4center(p,c0,r0,s0,w,h)
c=c0+0.5*w*tanh(p(1)); r=r0+0.5*h*tanh(p(2)); sx=s0*exp(p(3)); sy=s0*exp(p(4));
end
