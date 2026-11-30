function verify_cell_sampling
out = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
rows = [];
p = uwld_defaults();
p.aperture_m = p.main_radius_m;
iso = uwld_nikishov_scintillation(p);
for window = [.024 .048]
    n = round(window/(.024/288));
    dk = 2*pi/window;
    [X,Y] = meshgrid((1-n/2:n/2-1)*dk);
    for q = [0 3]
        for average = [false,true]
            normal = expected(1,X,Y,dk,q,average,iso.phi_n);
            long = expected(3,X,Y,dk,q,average,iso.phi_n);
            rows(end+1,:) = [window,n,q,average,long./normal]; %#ok<AGROW>
        end
    end
end
center = rows(rows(:,4)==0,5:8);
area = rows(rows(:,4)==1,5:8);
assert(all(abs(area(:,2)-1)<abs(center(:,2)-1)));
assert(all(abs(area(:,4)-1)<abs(center(:,4)-1)));
writetable(array2table(rows,'VariableNames',{'window_m','grid','subharmonics','area', ...
    'structure_parallel_rel','structure_perpendicular_rel','gradient_parallel_rel', ...
    'gradient_perpendicular_rel'}),fullfile(out,'相位谱格点对照.csv'));

volume = p; volume.anisotropy_ratio=3; volume.eddy_tilt_deg=0;
volume.spectrum_normalization='volume';
volume.geometry=uwld_turbulence_geometry(volume);
scaled=uwld_nikishov_scintillation(volume);
assert(abs(scaled.sigma_R2/iso.sigma_R2-3)<1e-8);
fprintf('PASS spectral-cell integrals and independent plane-wave scaling\n');
end

function s = expected(ratio,x,y,width,q,average,phi)
m = mass(x,y,width,ratio,average,phi);
m(x==0 & y==0)=0;
s = moments(m,x,y);
for level=1:q
    step=width/3^level;
    kx=step*[1 -1 0 1];
    ky=step*[0 1 1 1];
    s=s+2*moments(mass(kx,ky,step,ratio,average,phi),kx,ky);
end
end

function w = mass(x,y,width,ratio,average,phi)
nodes=0; weights=1;
if average
    nodes=[-.861136311594053 -.339981043584856 .339981043584856 .861136311594053]/2;
    weights=[.347854845137454 .652145154862546 .652145154862546 .347854845137454]/2;
end
w=zeros(size(x));
for j=1:numel(nodes)
    for k=1:numel(nodes)
        rad=hypot(ratio*(x+width*nodes(j)),y+width*nodes(k));
        rad(rad==0)=1;
        w=w+weights(j)*weights(k)*phi(rad);
    end
end
w=ratio*width^2*w;
end

function s=moments(w,x,y)
s=[sum(w.*4.*sin(x*.002).^2,'all'),sum(w.*4.*sin(y*.002).^2,'all'), ...
    sum(w.*x.^2,'all'),sum(w.*y.^2,'all')];
end
