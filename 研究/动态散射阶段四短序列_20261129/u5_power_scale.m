function u5_power_scale()
root=fileparts(mfilename('fullpath'));
prev=fullfile(fileparts(root),'动态散射估计器与应用验收_20261129');
addpath(root,prev);
u4_setup(prev);
d=load(fullfile(root,'原始帧','wave638000_frame001.mat'),'p','B','rays','families');
p=d.p;
p.input_w=5e-3;
p.frames=1;
w=uwld_wave(p,[],1);
raw=w.power_w*exp(-(p.absorption+p.scattering)*p.distance_m);
q=(raw+circshift(raw,-1,2))/2;
map=(q+circshift(q,-1,1))/2;
r=u3_trace(p,w.phase_rad,d.families(1),16,true,method="hybrid",terminal_depth_m=.6,detail=false);
a=d.rays{1};
e1=norm(map-5*d.B.map_w,'fro')/norm(map,'fro');
e2=norm(r.map_w-5*a.map_w,'fro')/norm(r.map_w,'fro');
ratio=sum(r.score_w,1)./sum(a.score_w,1);
assert(e1<1e-12 && e2<1e-12 && max(abs(ratio-5))<1e-12);
assert(isequal(r.status,a.status)&&isequal(r.order,a.order));
checks=struct('wave_seed',638000,'MC_seed',d.families(1),'t_s',0,'ballistic_rel_error',e1, ...
    'scatter_rel_error',e2,'power_ratios',ratio,'same_exit_and_scatter_order',true);
f=fopen(fullfile(root,'结果','1和5mW线性比例验证.json'),'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(checks,'PrettyPrint',true)); fclose(f);
fprintf('PASS 1/5 mW direct wave and transport comparison, scatter rel error %.2g.\n',e2);
end
