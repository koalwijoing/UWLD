function prepare(name)
here=fileparts(mfilename('fullpath')); root=fileparts(fileparts(here)); addpath(root);
if name=="wide"
    data=load(fullfile(here,'532nm_wide.mat'),'r'); r=data.r; radii=[.025 .05];
elseif name=="screen"
    fd=dir(fullfile(root,'结果','UWLD_20261203_145635*')); rs=uwld_load_results(fullfile(fd.folder,fd.name)); r=rs{1}; radii=.01;
else
    archive=name; if name=="101low", archive="101m"; end
    data=load(fullfile(root,'研究','阶段指标预演_20261203',archive+"_dynamic_raw.mat"),'r'); r=data.r;
    % Re-trace identical static parents because old arrivals store no exit xy.
    p=r.parameters; p.dual=true; p.main_radius_m=.025; p.comparison_radius_m=.05;
    nodes=r.edges_m(1:end-1); sc=uwld_scatter(p,nodes,@(~,~) []);
    assert(max(abs(sc.aperture_by_seed_w(:,2)-r.scattering.aperture_by_seed_w(:,1)))<1e-12);
    r.parameters=p; r.scattering=sc; r.aperture_radii_m=[.025 .05];
    % Historical metrics have one radius only. Supply its original numbers at the
    % correct column; newly introduced aperture has no historical field result.
    T=r.waves{1}.metrics;
    for suffix=["ballistic_w","scatter_w","joint_w"]
        key="aperture1_"+suffix; T.("aperture2_"+suffix)=T.(key); T.(key)=nan(height(T),1);
    end
    r.waves{1}.metrics=T; radii=[.025 .05];
end
if name=="101low"
    factor=0.05/r.parameters.input_w; r.parameters.input_w=.05;
    r.waves{1}.ballistic_map_w=r.waves{1}.ballistic_map_w*factor;
    r.scattering.map_w=r.scattering.map_w*factor;
    r.scattering.aperture_w=r.scattering.aperture_w*factor;
    r.scattering.aperture_by_seed_w=r.scattering.aperture_by_seed_w*factor;
    for k=1:numel(r.scattering.arrivals), r.scattering.arrivals{k}.power_w=r.scattering.arrivals{k}.power_w*factor; end
    for key=string(r.waves{1}.metrics.Properties.VariableNames)
        if startsWith(key,"aperture") && endsWith(key,"_w"), r.waves{1}.metrics.(key)=r.waves{1}.metrics.(key)*factor; end
    end
end
p=r.parameters; p.bit_rate=p.distance_m*1e6; p.noise_model='physical'; p.noise_bandwidth_hz=p.bit_rate/2;
p.thermal_density_a_sqrt_hz=100e-12; p.dark_current_a=0; p.background_power_w=0;
pitch=r.edges_m(2)-r.edges_m(1); rim=abs(r.x_m)>p.window_m*.45;
field=r.waves{1}.ballistic_map_w; edge=zeros(numel(r.time_s),1);
for f=1:numel(edge)
    b=field(:,:,f); edge(f)=1-sum(b(~rim,~rim),'all')/sum(b,'all');
end
for rad=radii
    s=uwld_current_replay_data(r,1,"medium",rad,IncludeProtected=true);
    ch=uwld_replay_channel(r,1,s);
    ball=[ch.ballistic_w,ch.protected_ballistic_w]; sca=[ch.scatter_w,ch.protected_scatter_w];
    good=[s.included_by_method(:,:,1),s.protected.included] & s.frame0>=2;
    power=ball+sca; assert(all(isfinite(power(good))));
    fixed=uwld_centered_aperture_power(r,1,rad);
    x=r.x_m(:).'; e=r.edges_m(:).'; da=uwld_disk_cells(x,e,mean(diff(x)),rad,[0 0]); db=uwld_disk_cells(x,e,mean(diff(e)),rad,[0 0]);
    wa=zeros(p.grid); wb=wa; wa(da.index)=da.weight; wb(db.index)=db.weight;
    delta=wa-wb; ids=find(delta~=0); pred=zeros(size(fixed));
    for idx=1:numel(fixed)
        im=double(field(:,:,idx))+r.scattering.map_w;
        pred(idx)=sum(im(ids).*delta(ids));
    end
    fprintf('R %.3f centered ref difference %.4g W, pitch discrepancy %.4g m, rel residual after boundary correction %.4g\n',rad,max(abs(fixed-power(:,1))),mean(diff(x))-mean(diff(e)),max(abs(fixed+pred-power(:,1)))/max(fixed));
    assert(~isempty(fixed) && max(abs(fixed+pred-power(:,1)))<1e-10*max(fixed));
    frame=s.frame0; seed=s.seed; delay=ch.delay{1};
    assert(~isempty(delay) && ~isempty(delay.delay_s),'Missing actual aperture delay profile');
    mc=r.scattering.aperture_by_seed_w(:,r.aperture_radii_m==rad);
    disk=uwld_disk_cells(r.x_m,r.edges_m,mean(diff(r.x_m)),rad,[0 0]); pix_scatter=sum(r.scattering.map_w(disk.index).*disk.weight);
    rates=p.bit_rate; angles=s.protected.command_xy_m;
    steps=sqrt(sum(diff(angles).^2,2)); %#ok<NASGU>
    meta=struct('window_m',p.window_m,'grid',p.grid,'radius_m',rad,'dx_m',pitch,'rate',rates,'edge_max',max(edge),'edge_mean',mean(edge),'scatter_l2',r.scattering.relative_l2_se); 
    save(fullfile(here,sprintf('ch_%s_%02d.mat',name,round(1000*rad))),'p','frame','seed','ball','sca','good','power','delay','edge','meta','mc','pix_scatter');
end
end




