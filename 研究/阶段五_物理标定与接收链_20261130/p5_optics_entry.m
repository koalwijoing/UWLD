function p5_optics_entry()
root=fileparts(mfilename('fullpath'));
project=fileparts(fileparts(root)); addpath(project);
p=uwld_defaults(); p.frames=1; p.turbulence=false; p.grid=288;
p.mie=false; p.scattering=0;
p.absorption=0; c=uwld_run(p);
p.absorption=.05; a=uwld_run(p);
L=p.distance_m;
w0=c.waves{1};
w1=a.waves{1};
m0=w0.metrics;
m1=w1.metrics;
v0=[sum(w0.ballistic_map_w,'all'),m0.aperture1_ballistic_w,m0.aperture2_ballistic_w];
v1=[sum(w1.ballistic_map_w,'all'),m1.aperture1_ballistic_w,m1.aperture2_ballistic_w];
assert(max(abs(v1./v0-exp(-p.absorption*L)))<=1e-12);
assert(max(abs(m1.width_x_m./m0.width_x_m-1))<=1e-12);
T=table(["window";"R3";"R055"],v0.',v1.',(v1./v0).',repmat(exp(-p.absorption*L),3,1), ...
    'VariableNames',{'region','without_W','absorbed_W','ratio','expected'});
writetable(T,fullfile(root,'结果','正式入口均匀吸收回归.csv'),'Encoding','UTF-8');
fprintf('PASS uwld_run no-scatter entry, independent exp(-aL) check. MATLAB %s.\n',version('-release'));
end
