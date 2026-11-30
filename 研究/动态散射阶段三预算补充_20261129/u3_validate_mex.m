function u3_validate_mex()
root=fileparts(mfilename('fullpath'));
p=u3_setup(root);
p.packets=8192;
w=uwld_wave(p,[],1);
phase=w.phase_rad;
t=tic;
a=u3_trace(p,phase,652101,16,true,method="hybrid",terminal_depth_m=.60,backend="matlab");
elapsedMatlab=toc(t);
prior=load(fullfile(fileparts(root),'动态散射阶段三_20261129','光晕专项','depth60_652101.mat'),'r');
assert(isequal(a.score_w(:,1:3),prior.r.score_w) && isequal(a.map_w,prior.r.map_w) && isequal(a.position_m,prior.r.position_m));
t=tic;
b=u3_trace(p,phase,652101,16,true,method="hybrid",terminal_depth_m=.60,backend="mex");
elapsedMex=toc(t);
delta=max(vecnorm(a.position_m-b.position_m,2,2));
maxScore=max(abs(a.score_w-b.score_w),[],'all');
assert(isequal(a.status,b.status) && isequal(a.order,b.order));
assert(delta<1e-9 && maxScore<1e-15 && max(abs(a.map_w-b.map_w),[],'all')<1e-15);
checks=struct('passed',true,'frozen_matlab_regression',true,'maximum_landing_delta_m',delta, ...
    'maximum_parent_score_delta_w',maxScore,'matlab_wall_s',elapsedMatlab,'mex_wall_s',elapsedMex, ...
    'exact_hit_mask',isequal(a.score_w>0,b.score_w>0),'speedup_wall',elapsedMatlab/elapsedMex);
assert(checks.exact_hit_mask);
f=fopen(fullfile(root,'加速验证.json'),'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(checks,'PrettyPrint',true));
fclose(f);
disp(checks);
end
