function lsb_fit_probe3(root)
if nargin<1, root=pwd; end
addpath(root,'-begin');
ds='E:\UWLD\数据集\UWLD-Sim-v0.1';
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
L = readtable(fullfile(ds,'labels.csv'),'TextType','string','Encoding','UTF-8');
frames = 1:5:100;  % 20 帧
variants = ["lsq","sep300","sep600"];
R = table();
for variant = variants
  for d = 1:3
    for f = frames
      img = double(mf.camera_e(:,:,f,d));
      tcl = [double(L.truth_col0(L.level==6 & L.wave_seed==638000 & L.frame0==f-1)), ...
             double(L.truth_row0(L.level==6 & L.wave_seed==638000 & L.frame0==f-1))];
      t0=tic; [pred,diag]=fit3(img,variant); tm=toc(t0)*1000;
      err = NaN; if pred.valid, err = hypot(pred.col0-tcl(1),pred.row0-tcl(2)); end
      R = [R; table(variant,d,f,pred.valid,pred.failure_reason,diag.exitflag,diag.fun,diag.iter, ...
          diag.sx,diag.sy,err,tm,'VariableNames',{'variant','dose','frame1','valid','reason','exitflag','fun','iter','sx','sy','err_px','runtime_ms'})]; %#ok<AGROW>
    end
  end
end
writetable(R,fullfile(root,'work','fit_probe3.csv'),'Encoding','UTF-8');
for variant = variants
  sub = R(R.variant==variant,:);
  fprintf('VARIANT %s: valid=%d/%d median_err=%.4f median_t=%.2f\n', variant, nnz(sub.valid), height(sub), median(sub.err_px(sub.valid)), median(sub.runtime_ms));
  for d=1:3
    s2=sub(sub.dose==d,:);
    fprintf('  dose%d valid=%d/%d median_err=%.4f fail_reasons=%s\n',d,nnz(s2.valid),height(s2),median(s2.err_px(s2.valid)),strjoin(unique(s2.reason(~s2.valid)),','));
  end
end
fprintf('PROBE3_OK\n');
end

function [pred,diag]=fit3(img,variant)
n=size(img,1); band=8; inside=false(n); inside((band+1):(n-band),(band+1):(n-band))=true;
border=img(~inside); bg=median(border); sd=1.4826*median(abs(border-bg));
positive=max(img-bg,0); rm=positive.'; [peak,ix]=max(rm(:)); [pc,pr]=ind2sub(size(rm),ix);
thr=max(4*sd,0.06*peak); rIn=6; r0=max(1,pr-rIn); r1=min(n,pr+rIn); c0=max(1,pc-rIn); c1=min(n,pc+rIn);
roi=img(r0:r1,c0:c1); [h,w]=size(roi); data=double(roi); pos=data-bg;
[~,i2]=max(pos(:)); [rp,cp]=ind2sub([h w],i2); [cc,rr]=meshgrid(1:w,1:h);
diag=struct('exitflag',NaN,'fun',NaN,'iter',NaN,'sx',NaN,'sy',NaN);
pred=struct('valid',false,'col0',NaN,'row0',NaN,'failure_reason',"");
if ~(peak>thr), pred.failure_reason="peak_below_threshold"; return; end
A0=max(pos(i2),eps); m=sum(pos(:));
if m>0
  sx0=sqrt(sum(pos(:).*(cc(:)-cp).^2)/m); sy0=sqrt(sum(pos(:).*(rr(:)-rp).^2)/m);
else
  sx0=2; sy0=2;
end
sx0=min(max(sx0,0.8),(w-1e-9)/2); sy0=min(max(sy0,0.8),(h-1e-9)/2);
switch variant
  case "lsq"
    lb=[0, 1, 1, 0.5, 0.5]; ub=[Inf, w, h, w-1e-6, h-1e-6];
    opts=optimoptions('lsqnonlin','Display','off','MaxIterations',100,'MaxFunctionEvaluations',400, ...
      'FunctionTolerance',1e-10,'StepTolerance',1e-10,'Algorithm','trust-region-reflective');
    resid=@(p) reshape(bg + p(1)*exp(-((cc-p(2)).^2)./(2*p(4).^2)-((rr-p(3)).^2)./(2*p(5).^2)) - data, [], 1);
    [p,~,ef,out]=lsqnonlin(resid,[A0,cp,rp,sx0,sy0],lb,ub,opts);
    A=p(1); c=p(2); r=p(3); sx=p(4); sy=p(5);
  case {"sep300","sep600"}
    if variant=="sep300", mi=300; mfev=700; else, mi=600; mfev=1200; end
    opts=optimset('Display','off','MaxIter',mi,'MaxFunEvals',mfev,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out]=fminsearch(@(p) sse4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h), zeros(1,4), opts);
    [A,c,r,sx,sy]=unpack4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h);
end
diag.exitflag=ef; diag.fun=out.funcCount; diag.iter=out.iterations; diag.sx=sx; diag.sy=sy;
if ef<=0, pred.failure_reason="fit_not_converged"; return; end
if any(~isfinite([A c r sx sy]))||~(A>0), pred.failure_reason="fit_not_converged"; return; end
if sx<0.5||sy<0.5||sx>=w||sy>=h, pred.failure_reason="invalid_parameters"; return; end
if c<0.5||c>w+0.5||r<0.5||r>h+0.5, pred.failure_reason="invalid_center"; return; end
pred.col0=c0+c-2; pred.row0=r0+r-2;
if pred.col0<0||pred.col0>n-1||pred.row0<0||pred.row0>n-1, pred.failure_reason="invalid_center"; return; end
pred.valid=true;
end
function sse=sse4(p,data,cc,rr,bg,c0,r0,s0x,s0y,w,h)
[c,r,sx,sy]=unpack4c(p,c0,r0,s0x,s0y,w,h);
wgt=exp(-((cc-c).^2)./(2*sx.^2)-((rr-r).^2)./(2*sy.^2));
d=data-bg; B=sum(wgt(:).*d(:)); W2=sum(wgt(:).^2); A=max(B/max(W2,eps),0);
res=d(:)-A*wgt(:); sse=sum(res.^2); if ~isfinite(sse), sse=1e300; end
end
function [A,c,r,sx,sy]=unpack4(p,data,cc,rr,bg,c0,r0,s0x,s0y,w,h)
[c,r,sx,sy]=unpack4c(p,c0,r0,s0x,s0y,w,h);
wgt=exp(-((cc-c).^2)./(2*sx.^2)-((rr-r).^2)./(2*sy.^2));
d=data-bg; B=sum(wgt(:).*d(:)); W2=sum(wgt(:).^2); A=max(B/max(W2,eps),0);
end
function [c,r,sx,sy]=unpack4c(p,c0,r0,s0x,s0y,w,h)
c=c0+0.5*w*tanh(p(1)); r=r0+0.5*h*tanh(p(2)); sx=s0x*exp(p(3)); sy=s0y*exp(p(4));
end
