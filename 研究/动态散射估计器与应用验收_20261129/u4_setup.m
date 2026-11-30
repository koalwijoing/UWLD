function p=u4_setup(root)
research=fileparts(root);
budget=fullfile(research,'动态散射阶段三预算补充_20261129');
addpath(root,budget,fullfile(research,'动态散射阶段三_20261129'));
p=u3_setup(budget);
p.frames=1;
p.fps=25;
p.wave_seed=638000;
end
