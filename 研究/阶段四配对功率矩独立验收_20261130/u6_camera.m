function u6_camera(replay)
if nargin==0, replay=false; end
root=fileparts(mfilename('fullpath'));
old=fullfile(fileparts(root),'动态散射阶段四短序列_20261129','结果','连续光场与统计.mat');
s=load(old,'Cmap','ballistic','x_m','t_s','wave_seeds');
s.wave_seeds=double(s.wave_seeds);
x=s.x_m(:).';
n=numel(x);
cfg=struct('pixel_m',5e-6,'magnifications',[.06 .03],'exposure_s',[.0005,.004,.020], ...
    'quantum_efficiency',.65,'optical_tap',2e-8,'photon_wavelength_m',532e-9, ...
    'bg_e_per_s',[500 40000 500000],'dark_e_per_s',.5,'read_e',2, ...
    'fullwell_e',12000,'bits',12,'camera_repeats',4,'rng_seed',659800);

fid=fopen(fullfile(root,'相机协议.json'),'w','n','UTF-8');
fwrite(fid,jsonencode(cfg,PrettyPrint=true),'char'); fclose(fid);
rng(660200,'twister');
for testLambda=[.1,5,1200]
    z=poisson_exact(testLambda*ones(1,16000));
    assert(abs(mean(z)-testLambda)<5*sqrt(testLambda/numel(z)));
    assert(abs(var(z)-testLambda)<.15*testLambda);
end
rng(cfg.rng_seed,'twister');
[X,Y]=meshgrid(x);
names=["最大位置","灰度加权","阈值质心","二维椭圆高斯"];
frames=numel(s.t_s)-1;
count=2*2*3*3*numel(s.wave_seeds)*frames*cfg.camera_repeats;
data=zeros(count*4,24);
idx=0;
m=0;
for grid=1:2
    mgn=cfg.magnifications(grid);
    ratio=round(cfg.pixel_m/mgn/(x(2)-x(1)));
    assert(abs(cfg.pixel_m/mgn/(x(2)-x(1))-ratio)<1e-10);
    axis=mean(reshape(x,ratio,[]),1);
    eligible=find(abs(axis)<=.003);
    xcam=axis(eligible);
    [XX,YY]=meshgrid(xcam);
    border=max(abs(XX),abs(YY))>=.0025;
    background_shape=max(.1,1+.35*XX/.003)+.8*exp(-((XX-.0014).^2+(YY+.0011).^2)/(2*.00045^2));
    pixels=numel(xcam);
    filename=fullfile(root,'原始',sprintf('camera_grid%d.mat',grid));
    if replay
        source=load(filename,'raw','meta');
        raw=source.raw;
        assert(isequal(size(raw),[pixels,pixels,count/2]));
        assert(all(source.meta(:,1)==((1:count/2).'+(grid-1)*count/2)));
    else
        raw=zeros(pixels,pixels,count/2,'uint16');
    end
    meta=zeros(count/2,12);
    kraw=0;
    for w=1:numel(s.wave_seeds)
        for f=1:frames
            dt=s.t_s(f+1)-s.t_s(f);
            for e=1:numel(cfg.exposure_s)
                ex=cfg.exposure_s(e);
                assert(ex<=dt);
                % 精确积分两点间的分段线性插值，仅使用实际有光场支持的时间区间。
                mu=ex/(2*dt);
                gain=(1-mu)*s.Cmap(:,:,f,w)+mu*s.Cmap(:,:,f+1,w);
                truthImage=(1-mu)*s.ballistic(:,:,f,w)+mu*s.ballistic(:,:,f+1,w);
                truth=moment(truthImage,X,Y);
                geom=shape(gain,X,Y);
                cropped=rebin(gain,n,ratio);
                cropped=cropped(eligible,eligible);
                assert(all(cropped>=0,'all'));
                for input=[1,5]
                    signal=cropped*input*cfg.optical_tap*ex*cfg.quantum_efficiency/(6.62607015e-34*299792458/cfg.photon_wavelength_m);
                    for b=1:numel(cfg.bg_e_per_s)
                        if b==1, spatial=ones(pixels); else, spatial=background_shape; end
                        bg=cfg.bg_e_per_s(b)*ex*spatial;
                        dark=cfg.dark_e_per_s*ex;
                        expected=signal+bg+dark;
                        pe=signal(:)./sqrt(expected(:)+cfg.read_e^2);
                        peakSNR=max(pe);
                        for rep=1:cfg.camera_repeats
                            if replay
                                dn=raw(:,:,kraw+1);
                            else
                                trueElectrons=poisson_exact(expected);
                                electrons=min(trueElectrons,cfg.fullwell_e)+cfg.read_e*randn(pixels);
                                dn=uint16(round(max(0,min(cfg.fullwell_e,electrons))*(2^cfg.bits-1)/cfg.fullwell_e));
                            end
                            saturated=mean(double(dn(:))==(2^cfg.bits-1));
                            kraw=kraw+1;
                            m=m+1;
                            raw(:,:,kraw)=dn;
                            meta(kraw,:)=[m,s.wave_seeds(w),f,s.t_s(f),input,ex,b,rep,truth,peakSNR,saturated];
                            image=double(dn);
                            image=max(0,image-median(image(border)));
                            for method=1:4
                                estimate=locate(image,XX,YY,method);
                                dx=estimate-truth;
                                idx=idx+1;
                                data(idx,:)=[m,grid,mgn,s.wave_seeds(w),f,s.t_s(f),input,ex,b,rep,method, ...
                                    peakSNR,saturated,norm(truth)*1e3,geom(1),geom(2),norm(dx)*1e6, ...
                                    norm(dx)<=cfg.pixel_m/mgn,all(isfinite(estimate)),1e3*estimate,1e3*truth,all(abs(estimate)<=.003)];
                            end
                        end
                    end
                end
            end
        end
    end
    assert(kraw==size(raw,3));
    assert(any(meta(:,6)==.0005) && any(meta(:,6)==.004) && any(meta(:,6)==.020));
    if replay, assert(isequal(raw,source.raw)); end
    tmp=[filename,'.partial'];
    save(tmp,'raw','meta','xcam','cfg','-v7');
    assert(movefile(tmp,filename,'f'));
end
assert(idx==size(data,1));
T=array2table(data,'VariableNames',{'camera_id','grid','magnification','wave_seed','frame','t_s','power_mw', ...
    'exposure_s','background_level','camera_repeat','method','peak_snr','saturation_fraction','truth_offset_mm', ...
    'width_ratio','shape_ecc','error_um','success_one_camera_pixel','valid','x_mm','y_mm','truth_x_mm','truth_y_mm','in_roi'});
T.method_name=names(T.method).';
writetable(T,fullfile(root,'结果','相机定位逐项.csv'),'Encoding','UTF-8');
fprintf('PASS %d raw images, %d localization evaluations. MATLAB %s.\n',m,idx,version('-release'));
end

function a=rebin(a,n,f)
P=sum(a,'all');
a=reshape(sum(reshape(a,f,n/f,n),1),n/f,n);
a=reshape(sum(reshape(a.',f,n/f,n/f),1),n/f,n/f).';
assert(abs(sum(a,'all')-P)<=1e-12*P);
end

function a=moment(I,X,Y)
a=[sum(I.*X,'all'),sum(I.*Y,'all')]/sum(I,'all');
end

function s=shape(I,X,Y)
c=moment(I,X,Y);
X=X-c(1); Y=Y-c(2);
C=[sum(I.*X.*X,'all'),sum(I.*X.*Y,'all');sum(I.*X.*Y,'all'),sum(I.*Y.*Y,'all')]/sum(I,'all');
d=eig(C);
s=[sqrt(d(2)/d(1)),sqrt(1-d(1)/d(2))];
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


function v=poisson_exact(lambda)
% Invert the Poisson CDF using MATLAB's regularized upper gamma function.
u=rand(size(lambda));
lo=-ones(size(lambda));
hi=ceil(lambda+8*sqrt(lambda+1)+12);
grow=gammainc(lambda,hi+1,'upper')<u;
while any(grow,'all')
    hi(grow)=2*hi(grow)+1;
    grow=gammainc(lambda,hi+1,'upper')<u;
end
while true
    active=hi-lo>1;
    if ~any(active,'all'), break; end
    index=find(active);
    mid=floor((lo(index)+hi(index))/2);
    below=gammainc(lambda(index),mid+1,'upper')<u(index);
    lo(index(below))=mid(below);
    hi(index(~below))=mid(~below);
end
v=hi;
end




