function lsb_fit_probe2(root)
if nargin<1, root=pwd; end
addpath(root,'-begin');
ds='E:\UWLD\数据集\UWLD-Sim-v0.1';
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
L = readtable(fullfile(ds,'labels.csv'),'TextType','string','Encoding','UTF-8');
frames = [1 5 14 23 37 50 61 78 83 99];
variants = ["sep_mom","sep_mom600","lsq"];
for variant = variants
  ok=0; tot=0; reasons=strings(0,1); errs=[]; tms=[];
  for d=1:3
    for f=frames
      img = double(mf.camera_e(:,:,f,d));
      truth = [L.truth_col0(L.level==6 & L.wave_seed==638000 & L.frame0==f-1), ...
               L.truth_row0(L.level==6 & L.wave_seed==638000 & L.frame0==f-1)];
      t0=tic; [pred,diag]=fit_variant2(img,variant); tm=toc(t0)*1000;
      tot=tot+1; tms(end+1)=tm; %#ok<AGROW>
      if pred.valid
        ok=ok+1; errs(end+1)=hypot(pred.col0-truth(1),pred.row0-truth(2)); %#ok<AGROW>
      else
        reasons(end+1)=string(pred.failure_reason)+sprintf("(exit=%d,fun=%d,sx=%.2f,sy=%.2f)",diag.fit_exitflag,diag.fit_fun_evals,diag.fit_width_col_px,diag.fit_width_row_px); %#ok<AGROW>
      end
    end
  end
  fprintf('VARIANT %-10s valid=%d/%d median_err=%.4fpx median_t=%.2fms\n',variant,ok,tot,median(errs),median(tms));
  if ~isempty(reasons)
    [gr,~]=findgroups(reasons); cnt=accumarray(gr,1);
    for k=1:numel(cnt), fprintf('   fail[%d] %s\n',cnt(k),reasons(find(gr==k,1))); end
  end
end
fprintf('PROBE2_OK\n');
end

function [pred,diag] = fit_variant2(img,variant)
n=size(img,1); band=8;
inside=false(n); inside((band+1):(n-band),(band+1):(n-band))=true;
border=img(~inside); bg=median(border); sd=1.4826*median(abs(border-bg));
positive=max(img-bg,0); rm=positive.'; [peak,ix]=max(rm(:)); [pc,pr]=ind2sub(size(rm),ix);
thr=max(4*sd,0.06*peak); rIn=6; r0=max(1,pr-rIn); r1=min(n,pr+rIn); c0=max(1,pc-rIn); c1=min(n,pc+rIn);
roi=img(r0:r1,c0:c1); [h,w]=size(roi); data=double(roi); pos=data-bg;
[~,i2]=max(pos(:)); [rp,cp]=ind2sub([h w],i2); [cc,rr]=meshgrid(1:w,1:h);
m=sum(pos(:)); A0=max(pos(i2),eps);
if m>0
  sx0=sqrt(sum(pos(:).*(cc(:)-cp).^2)/m); sy0=sqrt(sum(pos(:).*(rr(:)-rp).^2)/m);
else
  sx0=2; sy0=2;
end
sx0=min(max(sx0,0.8),min(w,h)/3); sy0=min(max(sy0,0.8),min(w,h)/3);
diag=struct('fit_exitflag',NaN,'fit_fun_evals',NaN,'fit_iterations',NaN,'fit_width_col_px',NaN,'fit_width_row_px',NaN);
pred=struct('valid',false,'col0',NaN,'row0',NaN,'failure_reason',"");
if ~(peak>thr), pred.failure_reason="peak_below_threshold"; return; end
lim=8;
switch variant
  case "sep_mom"
    opts=optimset('Display','off','MaxIter',300,'MaxFunEvals',700,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out]=fminsearch(@(p) sse4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h), zeros(1,4), opts);
    [A,c,r,sx,sy]=unpack4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h);
  case "sep_mom600"
    opts=optimset('Display','off','MaxIter',600,'MaxFunEvals',1200,'TolX',1e-6,'TolFun',1e-6);
    [p,~,ef,out]=fminsearch(@(p) sse4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h), zeros(1,4), opts);
    [A,c,r,sx,sy]=unpack4(p,data,cc,rr,bg,cp,rp,sx0,sy0,w,h);
  case "lsq"
    % lsqnonlin：参数 [A,c,r,sx,sy] 关于数据残差；边界 A>=0、中心在 ROI、宽度 [0.5, 边)
    lb=[0, 1, 1, 0.5, 0.5]; ub=[Inf, w, h, w-1e-6, h-1e-6];
    p0=[A0, cp, rp, sx0, sy0];
    opts=optimoptions('lsqnonlin','Display','off','MaxIterations',100,'MaxFunctionEvaluations',400, ...
        'FunctionTolerance',1e-8,'StepTolerance',1e-8,'Algorithm','trust-region-reflective');
    resid=@(p) reshape(bg + p(1)*exp(-((cc-p(2)).^2)/(2*p(4)^2)-((rr-p(3)).^2)/(2*p(5)^2)) - data, [], 1);
    [p,~,ef,out]=lsqnonlin(resid,p0,lb,ub,opts);
    A=p(1); c=p(2); r=p(3); sx=p(4); sy=p(5);
end
diag.fit_exitflag=ef; diag.fit_fun_evals=out.funcCount; diag.fit_iterations=out.iterations;
diag.fit_width_col_px=sx; diag.fit_width_row_px=sy;
if ef<=0, pred.failure_reason="fit_not_converged"; return; end
if any(~isfinite([A c r sx sy]))||~(A>0), pred.failure_reason="fit_not_converged"; return; end
if sx<0.5||sy<0.5||sx>=w||sy>=h, pred.failure_reason="invalid_parameters"; return; end
if c<0.5||c>w+0.5||r<0.5||r>h+0.5, pred.failure_reason="invalid_center"; return; end
pred.col0=c0+c-2; pred.row0=r0+r-2;
if pred.col0<0||pred.col0>n-1||pred.row0<0||pred.row0>n-1, pred.failure_reason="invalid_center"; return; end
pred.valid=true; pred.failure_reason="";
end

function sse=sse4(p,data,cc,rr,bg,c0,r0,s0x,s0y,w,h)
[c,r,sx,sy]=unpack4center(p,c0,r0,s0x,s0y,w,h);
wgt=exp(-((cc-c).^2)./(2*sx.^2)-((rr-r).^2)./(2*sy.^2));
d=data-bg; B=sum(wgt(:).*d(:)); W2=sum(wgt(:).^2); A=max(B/max(W2,eps),0);
res=d(:)-A*wgt(:); sse=sum(res.^2); if ~isfinite(sse), sse=1e300; end
end
function [A,c,r,sx,sy]=unpack4(p,data,cc,rr,bg,c0,r0,s0x,s0y,w,h)
[c,r,sx,sy]=unpack4center(p,c0,r0,s0x,s0y,w,h);
wgt=exp(-((cc-c).^2)./(2*sx.^2)-((rr-r).^2)./(2*sy.^2));
d=data-bg; B=sum(wgt(:).*d(:)); W2=sum(wgt(:).^2); A=max(B/max(W2,eps),0);
end
function [c,r,sx,sy]=unpack4center(p,c0,r0,s0x,s0y,w,h)
c=c0+0.5*w*tanh(p(1)); r=r0+0.5*h*tanh(p(2)); sx=s0x*exp(p(3)); sy=s0y*exp(p(4));
end
