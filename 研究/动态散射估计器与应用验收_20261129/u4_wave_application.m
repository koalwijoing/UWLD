function u4_wave_application()
root=fileparts(mfilename('fullpath'));
p=u4_setup(root);
for seed=[638000,638002]
    p.wave_seed=seed;
    wave=uwld_wave(p,[],1);
    nodes=wave.x_m(:).';
    dx=p.window_m/p.grid;
    scale=exp(-(p.absorption+p.scattering)*p.distance_m);
    raw=wave.power_w*scale;
    ballistic=align(raw);
    edges=[nodes-dx/2,nodes(end)+dx/2];
    radius=[p.main_radius_m,p.comparison_radius_m];
    ap=zeros(1,2);
    for k=1:2
        disk=uwld_disk_cells(nodes,edges,dx,radius(k),[0,0]);
        ap(k)=sum(raw(disk.index).*disk.weight);
    end
    x=nodes+dx/2;
    waveFine=shared_band(p,wave.phase_rad,scale);
    d=struct('wave_seed',seed,'ballistic_w',ballistic,'b_aperture_w',ap,'x_m',x,'dx_m',dx, ...
        'wFine288',waveFine,'wave_fine_vs_native_l2',norm(waveFine-ballistic,'fro')/norm(ballistic,'fro'), ...
        'power_closure_rel',sum(ballistic,'all')/(p.input_w*scale)-1);
    assert(abs(d.power_closure_rel)<1e-10);
    save(fullfile(root,'联合精度',sprintf('wave_%d.mat',seed)),'d','p','-v7');
    fprintf('Wave seed %d, shared-band L2 = %.4g%%\n',seed,100*d.wave_fine_vs_native_l2);
end
end

function f=align(raw)
q=(raw+circshift(raw,-1,2))/2;
f=(q+circshift(q,-1,1))/2;
end

function f=shared_band(p,phase,scale)
n=2*p.grid;
dx=p.window_m/n;
x=(0:n-1)*dx-p.window_m/2;
[X,Y]=meshgrid(x);
freq=[0:n/2-1,-n/2:-1]/p.window_m;
[kx,ky]=meshgrid(freq);
dz=p.distance_m/p.layers;
arg=-1i*pi*(p.wavelength_m/p.water_index)*dz*(kx.^2+ky.^2);
half=exp(arg/2); full=exp(arg);
u=exp(-(X.^2+Y.^2)/p.waist_m^2);
u=u*sqrt(p.input_w/(sum(u.^2,'all')*dx^2));
u=ifft2(fft2(u).*half);
for k=1:p.layers
    fine=real(interpft(interpft(phase(:,:,k),n,1),n,2));
    u=u.*exp(1i*fine);
    if k<p.layers
        u=ifft2(fft2(u).*full);
    else
        u=ifft2(fft2(u).*half);
    end
end
fine=align(abs(u).^2*(scale*dx^2));
f=reshape(sum(sum(reshape(fine,2,p.grid,2,p.grid),1),3),p.grid,p.grid);
end
