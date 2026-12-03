function ten_pilot
here=fileparts(mfilename('fullpath')); research=fileparts(here); project=fileparts(research);
addpath(project,fullfile(research,'动态散射阶段三预算补充_20261129'));
p=u3_setup(fullfile(research,'动态散射阶段三预算补充_20261129'));
folders=dir(fullfile(research,'5m与10m同条件验证*','UWLD_20261127_193635*'));
runs=uwld_load_results(fullfile(folders(1).folder,folders(1).name)); r=runs{1};
f=fieldnames(r.parameters); for i=1:numel(f), p.(f{i})=r.parameters.(f{i}); end
p.frames=1; p.wave_seed=r.wave_seeds(1); p.packets=16384;
w=uwld_wave(p,[],1); b=w.power_w*r.extinction_factor;
b=(b+circshift(b,-1,2))/2; b=(b+circshift(b,-1,1))/2;
err=norm(b-r.waves{1}.ballistic_map_w(:,:,1),'fro')/norm(b,'fro');
fprintf('wave relative difference %.12g\n',err); assert(err<1e-6,'Historical wave mismatch');
x=r.x_m(:); shift=[sum(b,1)*x sum(b,2).'*x]/sum(b,'all');
stats=[]; maps=zeros(p.grid,p.grid,3,3);
for j=1:3
    seed=892300+j; timer=tic;
    s=u3_trace(p,[],seed,16,true,method="stratified",detail=false);
    c=u3_trace(p,w.phase_rad,seed,16,true,method="stratified",detail=false);
    assert(max(abs([s.closure_rel c.closure_rel]))<1e-10);
    xy=s.position_m(:,1:2)+shift; dx=p.window_m/p.grid;
    weights=(p.input_w/p.packets)*s.launch_weight.*exp(-p.absorption*s.length_m);
    valid=s.order>0 & s.status==1 & s.direction(:,3)>=cosd(p.fov_deg);
    keep=valid & all(xy>=-p.window_m/2 & xy<p.window_m/2,2);
    ij=floor((xy(keep,:)+p.window_m/2)/dx)+1;
    maps(:,:,1,j)=s.map_w; maps(:,:,2,j)=accumarray(ij(:,[2 1]),weights(keep),[p.grid p.grid]); maps(:,:,3,j)=c.map_w;
    elapsed=toc(timer);
    for k=1:2
        radii=[p.main_radius_m p.comparison_radius_m]; inc=valid & sum(xy.^2,2)<=radii(k)^2;
        a=sum(s.score_w(:,1+k)); h=sum(weights(inc)); z=sum(c.score_w(:,1+k));
        stats(end+1,:)=[seed,radii(k)*1000,a,h,z,z-a,z-h,nnz(s.score_w(:,1+k)),nnz(inc),nnz(c.score_w(:,1+k)),elapsed,s.closure_rel,c.closure_rel];
    end
    fprintf('paired group %d wall %.2fs\n',j,elapsed);
end
T=array2table(stats,'VariableNames',{'seed','radius_mm','fixed_W','shifted_W','curved_W','C_minus_B_W','C_minus_Bp_W','hits_B','hits_Bp','hits_C','pair_wall_s','closure_B','closure_C'});
writetable(T,fullfile(here,'十米配对.csv')); save(fullfile(here,'十米快照.mat'),'shift','maps','p','err','T','-v7');
disp(T);
end
