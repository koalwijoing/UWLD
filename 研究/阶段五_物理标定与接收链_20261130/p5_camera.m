function p5_camera()
root=fileparts(mfilename('fullpath'));
old=fullfile(fileparts(root),'阶段四配对功率矩独立验收_20261130');
cfg=jsondecode(fileread(fullfile(root,'冻结协议.json')));
ref=readtable(fullfile(old,'结果','相机定位逐项.csv'),'Encoding','UTF-8');
[~,idx]=sortrows([ref.camera_id,ref.method]);
ref=ref(idx,:);
assert(height(ref)==32832);
rows=zeros(8208*3*4,19);
k=0;
referenceError=0;
for g=1:2
    q=load(fullfile(old,'原始',sprintf('camera_grid%d.mat',g)));
    [X,Y]=meshgrid(q.xcam);
    mm=cfg.camera.region_mm;
    region=max(abs(X),abs(Y))>=cfg.camera.border_min_mm/1000;
    keepRadius=(q.xcam(2)-q.xcam(1));
    width=2*floor((cfg.camera.local_opening_width_mm/1000)/keepRadius/2)+1;
    F=[ones(numel(X),1), X(:)*1000/mm,Y(:)*1000/mm];
    for j=1:size(q.raw,3)
        M=q.meta(j,:);
        id=M(1); seed=M(2);
        assert(ismember(seed,[cfg.camera.dev(:);cfg.camera.evaluation(:)]));
        base=4*(id-1);
        assert(all(ref.camera_id(base+(1:4))==id));
        img=double(q.raw(:,:,j));
        sat=img>=cfg.camera.saturation_dn;
        bg0=median(img(region));
        back=plane_fit(img,F,region&~sat,bg0,cfg.camera);
        affine=max(0,img-back);
        er=movmin(movmin(affine,width,1),width,2);
        opened=movmax(movmax(er,width,1),width,2);
        backgrounds={max(0,img-bg0),affine,max(0,affine-opened)};
        for correction=1:3
            signal=backgrounds{correction};
            for method=1:4
                a=locate(signal,X,Y,method);
                dist=norm(a-M(9:10));
                good=all(isfinite(a));
                if correction==1
                    oldError=ref.error_um(base+method);
                    assert(isnan(oldError)==isnan(dist));
                    if isfinite(dist), referenceError=max(referenceError,abs(dist*1e6-oldError)); end
                    assert((dist<=keepRadius)==logical(ref.success_one_camera_pixel(base+method)));
                end
                in=good && all(abs(a)<=mm/1000);
                k=k+1;
                rows(k,:)=[g,id,seed,M(3),M(5:8),correction,method,dist*1e6,dist<=keepRadius,in,good,mean(sat,'all'), ...
                    a*1e3,M(9:10)*1e3];
            end
        end
    end
end
assert(k==size(rows,1) && referenceError<=cfg.camera.baseline_tol_um, '传统基线未能复现');
T=array2table(rows,'VariableNames',{'grid','camera_id','wave_seed','frame','power_mw','exposure_s', ...
    'background_level','repeat','correction','method','error_um','one_pixel','in_roi','finite','saturation_fraction', ...
    'x_mm','y_mm','truth_x_mm','truth_y_mm'});
T.is_evaluation=ismember(T.wave_seed,cfg.camera.evaluation);
writetable(T,fullfile(root,'结果','相机定位逐帧.csv'),'Encoding','UTF-8');
save(fullfile(root,'原始','相机配对评分.mat'),'T','referenceError','-v7');
fprintf('MATLAB %s. Camera pairs %d. Historical method max difference %.9g um.\n',version('-release'),height(T),referenceError);
end

function bg=plane_fit(img,F,mask,baseline,cfg)
% Fit a robust local plane to border samples only; clipped DN do not enter the fit.
D=F(mask(:),:);
y=img(mask);
if numel(y)<9 || rank(D)<3
    bg=baseline*ones(size(img));
    return
end
q=D\y;
for k=1:cfg.robust_iterations
    r=y-D*q;
    noise=max(1,1.4826*median(abs(r-median(r))));
    weight=sqrt(min(1,cfg.huber_c*noise./max(abs(r),eps)));
    q=(D.*weight)\(y.*weight);
end
bg=max(0,reshape(F*q,size(img)));
end


function a=moment(I,X,Y)
a=[sum(I.*X,'all'),sum(I.*Y,'all')]/sum(I,'all');
end

function c=locate(I,X,Y,method)
[peak,k]=max(I(:));
if ~isfinite(peak) || peak<=0
    c=[NaN,NaN]; return
end
switch method
    case 1
        c=[X(k),Y(k)];
    case 2
        c=moment(I,X,Y);
    case 3
        c=moment(I.*(I>=.2*peak),X,Y);
    case 4
        keep=I>=.1*peak;
        x=X(keep)*1e3; y=Y(keep)*1e3;
        v=I(keep)/peak; w=sqrt(v);
        A=[ones(size(x)),x,y,x.^2,x.*y,y.^2].*w;
        if rank(A)<6
            c=[NaN,NaN]; return
        end
        q=A\(log(v).*w);
        H=[q(4),q(5)/2;q(5)/2,q(6)];
        if ~all(eig(H)<0) || rcond(H)<1e-10
            c=[NaN,NaN];
        else
            c=(-.5*(H\q(2:3))).'*1e-3;
        end
end
end



