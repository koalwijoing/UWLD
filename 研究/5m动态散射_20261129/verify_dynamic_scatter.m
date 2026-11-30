function checks=verify_dynamic_scatter(p)
% 独立极限和生产直线散射回归，单独于正式配对试验。
p.grid=96;
p.layers=20;
p.frames=2;
p.packets=2048;
p.mc_count=1;
p.nee=false;
p.velocity_mode='uniform';
p.vx_m_s=0;
p.vy_m_s=0;
p.wave_count=1;
nodes=((0:p.grid-1)-p.grid/2)*(p.window_m/p.grid);
s=uwld_scatter(p,nodes);
base=trace_dynamic_scatter(p,[],p.mc_seed,4,false);
assert(max(abs(s.map_w-base.map_w),[],'all')<1e-16);
assert(max(abs(s.aperture_w-sum(base.score_w(:,2:3),1)))<1e-16);
assert(max(abs(s.ledger.circle_direct_w-base.direct_w(2:3)))<1e-16);
assert(s.ledger.scatter_events==sum(base.order));
zero=trace_dynamic_scatter(p,zeros(p.grid,p.grid,p.layers),p.mc_seed,4,false);
assert(isequal(base.status,zero.status) && isequal(base.order,zero.order));
zeroError=max(vecnorm(base.position_m-zero.position_m,2,2));
assert(zeroError<1e-9 && max(abs(base.length_m-zero.length_m))<1e-9);
assert(abs(zero.closure_rel)<1e-12);
p.scattering=0;
p.absorption=0;
noCollision=trace_dynamic_scatter(p,[],p.mc_seed,4,true);
assert(nnz(noCollision.order)==0 && all(noCollision.status==1));
assert(nnz(noCollision.score_w)==0 && nnz(noCollision.map_w)==0);
assert(abs(noCollision.forward_w-p.input_w)<1e-14);
p.absorption=.05;
absorption=trace_dynamic_scatter(p,[],p.mc_seed,4,true);
assert(isequal(absorption.position_m,noCollision.position_m));
assert(abs(absorption.forward_w-mean(p.input_w*exp(-p.absorption*absorption.length_m)))<1e-14);

withCapture=uwld_wave(p,[],[1,2]);
withoutCapture=uwld_wave(p);
assert(isequal(withCapture.power_w,withoutCapture.power_w));
assert(isequal(withCapture.phase_rad(:,:,:,1),withCapture.phase_rad(:,:,:,2)));
assert(isequal(withCapture.phase_time_s,[0;1/p.fps]));
assert(~isfield(withoutCapture,'phase_rad'));

p.absorption=0;
r=trace_dynamic_scatter(p,withCapture.phase_rad(:,:,:,1),p.mc_seed,8,true);
assert(all(r.status==1) && r.absorbed_w==0 && abs(r.closure_rel)<1e-12);
assert(norm(r.position_m(:,1:2)-noCollision.position_m(:,1:2),'fro')>1e-7);

checks=struct('production_analog_map_and_circles',true,'zero_gradient_max_landing_delta_m',zeroError, ...
    'no_scattering_zero_scatter_score',true,'path_absorption',true, ...
    'phase_capture_wave_bitwise_identical',true,'zero_frozen_velocity_equal_phase',true, ...
    'nonzero_phase_no_scatter_ray_bending',true);
fprintf('PASS static production regression, zero-gradient paths (%.3g m), absorption, energy and phase capture\n',zeroError);
end
