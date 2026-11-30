function [field,meta]=s3_outer(p,native,outerSeed,t)
% 单快照的 96 mm 全局 FFT，相同 dx，中心拼接原始 24 mm 光束相位。
dx=p.window_m/p.grid;
width=.096;
n=round(width/dx);
assert(mod(n,2)==0 && abs(width/n-dx)<1e-14 && p.layers==160 && p.subharmonic_levels==0);
assert(strcmp(p.turbulence_spectrum,'nikishov') && strcmp(p.velocity_mode,'profile') && ...
    p.anisotropy_ratio==1 && p.eddy_transverse_scale==1 && isempty(p.phase_profile), ...
    '外场首轮只采用各向同性、恒定谱强度的 Nikishov 基线。');
[xx,yy]=meshgrid(2*pi*[0:n/2-1,-n/2:-1]/width);
k=hypot(xx,yy);
k(1)=1;
eta=(p.nu^3/p.epsilon)^.25;
v=k*eta;
d=8.284*v.^(4/3)+12.978*v.^2;
mix=exp(-.01863*d)+exp(-.00019*d)/p.omega^2-2*exp(-.00941*d)/p.omega;
psd=.388e-8*p.epsilon^(-1/3)*p.chi_t*k.^(-11/3).*(1+2.35*v.^(2/3)).*mix;
psd(1,1)=0;
psd(n/2+1,:)=0;
psd(:,n/2+1)=0;
phaseScale=2*pi*(2*pi/p.wavelength_m)^2*p.distance_m/p.layers;
gain=sqrt(psd*phaseScale)*(2*pi/width/n);
velocity=[.0020,.0002;.0012,-.0011;-.0009,.0014;.0018,.0008; ...
        -.0010,-.0012;.0011,.0017;-.0014,.0005;.0008,-.0017];
index=n/2+(-p.grid/2:p.grid/2-1)+1;
nodes=(-p.grid/2:p.grid/2-1)*dx;
r=min(1,max(0,(abs(nodes)-.010)/.0015));
taper=(1-r).^2.*(1+2*r);
join=taper.'*taper;
rngOuter=RandStream('mt19937ar','Seed',outerSeed);
field=zeros(n,n,p.layers,'single');
k0=2*pi/p.wavelength_m;
maxDelta=0;
for j=1:p.layers
    group=ceil(j/(p.layers/8));
    if mod(j-1,p.layers/8)==0
        multiplier=gain.*exp(-1i*t*(xx*velocity(group,1)+yy*velocity(group,2)));
    end
    phase=ifft2(fft2(randn(rngOuter,n,n)).*multiplier,'symmetric')*n^2;
    local=native(:,:,j)-mean(native(:,:,j),'all');
    phase(index,index)=join.*local+(1-join).*phase(index,index);
    field(:,:,j)=single(phase/k0);
    core=abs(nodes)<=.010;
    saved=double(field(index(core),index(core),j));
    maxDelta=max(maxDelta,max(abs(saved-local(core,core)/k0),[],'all'));
end
assert(maxDelta<1e-14,'公共内核投影变动过大。');
meta=struct('width_m',width,'grid',n,'dx_m',dx,'index',index,'native_half_m',p.window_m/2, ...
    'join_start_m',.010,'join_end_m',.0115,'outer_seed',outerSeed, ...
    'native_core_projected_error_m',maxDelta);
end
