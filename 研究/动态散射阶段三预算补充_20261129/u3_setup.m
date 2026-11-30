function p=u3_setup(root)
project=fileparts(fileparts(root));
addpath(project,fullfile(project,'研究','动态散射阶段一二_20261129'), ...
    fullfile(project,'研究','动态散射阶段三_20261129'),root);
p=uwld_defaults();
p.grid=288; p.layers=160; p.frames=1; p.wave_count=1;
p.mc_count=1; p.nee=false; p.wave_seed=638000;
end
