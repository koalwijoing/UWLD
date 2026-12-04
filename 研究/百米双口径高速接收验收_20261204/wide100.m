function wide100
here=fileparts(mfilename('fullpath')); root=fileparts(fileparts(here)); addpath(root);
src=dir(fullfile(root,'结果','UWLD_20261203_145635*','结果概要.json'));
info=jsondecode(fileread(fullfile(src.folder,src.name))); p=info.parameters;
p.window_m=.144; p.grid=432; p.main_radius_m=.025; p.comparison_radius_m=.050; p.dual=true;
p.bit_rate=1e8; p.noise_model='physical'; p.noise_bandwidth_hz=50e6;
% Independent ordinary MC replicates on the larger receiving plane.
p.mc_count=5; p.packets=256000; p.nee=false;
writelines(jsonencode(p,PrettyPrint=true),fullfile(here,'532nm_config.json'),Encoding='UTF-8');
r=uwld_run(p,@(a,b) fprintf('%.1f%% %s\n',100*a,b),6,false);
assert(all(isfinite(r.waves{1}.metrics.aperture1_joint_w)));
save(fullfile(here,'532nm_wide.mat'),'r','-v7.3');
end
