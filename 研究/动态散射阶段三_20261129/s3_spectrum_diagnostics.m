function s3_spectrum_diagnostics()
out=fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
p=uwld_defaults();
p.grid=288;
p.layers=160;
p.frames=2;
p.fps=1.25;
rho=[.0008,.002,.004];
dx=p.window_m/p.grid;
gap=round(rho/dx);
rows=table();
for seed=638000:638001
    p.wave_seed=seed;
    for q=[0,3,6]
        p.subharmonic_levels=q;
        w=uwld_wave(p,[],1:2);
        for j=1:p.frames
            phase=w.phase_rad(:,:,:,j);
            phase=phase-mean(phase,[1,2]);
            for r=1:numel(gap)
                g=gap(r);
                dxStructure=mean((phase(:,1+g:end,:)-phase(:,1:end-g,:)).^2,'all');
                dyStructure=mean((phase(1+g:end,:,:)-phase(1:end-g,:,:)).^2,'all');
                rows=[rows;table(seed,w.phase_time_s(j),q,g*dx,dxStructure,dyStructure, ...
                    'VariableNames',{'wave_seed','time_s','subharmonic_level','rho_m','Dx_rad2','Dy_rad2'})]; %#ok<AGROW>
            end
        end
    end
end
writetable(rows,fullfile(out,'剖面与覆盖','0_3_6子谐波相位结构函数.csv'),'Encoding','UTF-8');
u=linspace(0,1,4097);
profiles=[30*u.^2.*(1-u).^2;140*u.^3.*(1-u).^3;60*u.^3.*(1-u).^2];
mu=(0:120)*pi/10;
spectrum=zeros(numel(mu),3);
for i=1:numel(mu)
    spectrum(i,:)=abs(trapz(u,profiles.*exp(-1i*mu(i)*u),2)).^2;
end
assert(max(abs(spectrum(1,:)-1))<1e-12);
writetable(array2table([mu.',spectrum],'VariableNames',{'kz_dz','beta33','beta44','beta43'}), ...
    fullfile(out,'剖面与覆盖','单层轴向谱包络.csv'),'Encoding','UTF-8');
end
