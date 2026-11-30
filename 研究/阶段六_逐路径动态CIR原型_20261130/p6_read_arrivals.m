function T=p6_read_arrivals(case_file)
% Original per-connection table; the time axes remain separate to retain ps resolution.
s=load(case_file,'events','frame','t_s','wave_seed','mc_seed');
parent=fileparts(case_file);
w=load(fullfile(parent,sprintf('wave_%d_%03d.mat',s.wave_seed,s.frame)),'p');
p=w.p;
e=s.events;
assert(size(e,2)==23);
n=size(e,1);
T=array2table(e,'VariableNames',{'parent_id','scatter_order','branch','direction_slot','x_m','y_m','z_m', ...
    'exit_dx','exit_dy','exit_dz','connection_dx','connection_dy','connection_dz','prefix_arc_m','last_leg_m', ...
    'geometric_path_m','index_perturbation_path_m','power_w','in_window','in_R3mm','in_R055mm','prefix_dn_m','last_leg_dn_m'});
T.wave_seed=repmat(s.wave_seed,n,1);
T.mc_seed=repmat(s.mc_seed,n,1);
T.frame=repmat(s.frame,n,1);
T.channel_time_s=repmat(s.t_s,n,1);
T.optical_path_proxy_m=p.water_index*T.geometric_path_m+T.index_perturbation_path_m;
T.reference_flight_s=repmat(p.water_index*p.distance_m/299792458,n,1);
T.uniform_excess_s=p.water_index*(T.geometric_path_m-p.distance_m)/299792458;
T.proxy_excess_s=T.uniform_excess_s+T.index_perturbation_path_m/299792458;
T.proxy_flight_s=T.reference_flight_s+T.proxy_excess_s;
T.gain=T.power_w/p.input_w;
end

