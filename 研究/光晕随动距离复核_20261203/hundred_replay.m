function hundred_replay
here=fileparts(mfilename('fullpath')); project=fileparts(fileparts(here)); addpath(project);
folder=dir(fullfile(project,'结果','UWLD_20261203_145635*'));
rs=uwld_load_results(fullfile(folder.folder,folder.name));r=rs{1}; assert(r.parameters.distance_m==100);
rp=r; rp.parameters.halo_motion='comoving'; x=r.x_m(:); dx=x(2)-x(1);
d=uwld_disk_cells(x,r.edges_m,dx,.01,[0 0]); m=r.waves{1}.metrics;
s=r.scattering.map_w; sf=sum(s(d.index).*d.weight); rows=[];
for i=1:height(m)
    b=r.waves{1}.ballistic_map_w(:,:,i); [h,info]=uwld_halo_frame(rp,1,i);
    a=b+s; z=b+h; fixed=m.aperture1_ballistic_w(i)+r.scattering.aperture_w(1);
    assert(abs(fixed-m.aperture1_joint_w(i))<1e-12 && sf>0);
    g=sum(h(d.index).*d.weight); bal=m.aperture1_ballistic_w(i); est=bal+g;
    center=@(im) [sum(im,1)*x sum(im,2).'*x]/sum(im,'all');
    assert(norm(center(a)-[m.center_x_m(i) m.center_y_m(i)])<1e-9);
    cfg=struct('seed',r.wave_seeds(1),'dose','medium','level',r.parameters.subharmonic_levels,'noise_enabled',true,'truth_m',info.ballistic_center_m);
    cx=x;
    if strcmp(r.parameters.display,'half')
        a=half(a); z=half(z); cx=(x(1:2:end)+x(2:2:end))/2;
    end
    A=uwld_localize(a,cx,cfg,i); Z=uwld_localize(z,cx,cfg,i);
    rows(end+1,:)=[i,m.time_s(i),fixed,est,bal,sf,g,r.scattering.aperture_w(1),...
        (g-sf)/fixed,norm(info.shift_m),info.retained_fraction,norm(center(b+h)-center(b+s)),A.error_px(:).' Z.error_px(:).'];
end
T=array2table(rows,'VariableNames',{'frame','time_s','fixed_production_W','shifted_production_W','ballistic_W','fixed_map_disk_W','shifted_map_disk_W','fixed_MC_disk_W','motion_fraction_of_total','shift_m','retained','joint_centroid_change_m','B_centroid_px','B_connected_px','Bp_centroid_px','Bp_connected_px'});
writetable(T,fullfile(here,'百米逐帧.csv')); disp(T(61,:));
end
function y=half(a)
y=a(1:2:end,1:2:end)+a(2:2:end,1:2:end)+a(1:2:end,2:2:end)+a(2:2:end,2:2:end);
end

