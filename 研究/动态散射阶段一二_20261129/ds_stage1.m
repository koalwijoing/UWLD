function ds_stage1()
folder=fileparts(mfilename('fullpath'));
out=fullfile(folder,'阶段一');
addpath(fileparts(fileparts(folder)));
p=uwld_defaults();
p.grid=288; p.layers=160;
p.frames=2; p.fps=1.25; p.packets=1536; p.nee=false;
p.wave_count=1; p.mc_count=1;
waveSeeds=[638000,638001];
raySeeds=[650011,650012];
steps=[4,8,16,32];

checks=limiting_cases(p);
rows=table();
for i=1:numel(waveSeeds)
    p.wave_seed=waveSeeds(i);
    w=uwld_wave(p,[],1:p.frames);
    for j=1:p.frames
        t=w.phase_time_s(j);
        rays=cell(numel(steps),1);
        for k=1:numel(steps)
            timer=tic;
            rays{k}=ds_trace(p,w.phase_rad(:,:,:,j),raySeeds(i),steps(k),true,time_s=t);
            rays{k}.seconds=toc(timer);
        end
        fine=rays{end};
        for k=1:numel(steps)
            a=rays{k};
            both=a.score_w(:,1)>0 & fine.score_w(:,1)>0;
            rms=1e6*sqrt(mean(sum((a.position_m(both,1:2)-fine.position_m(both,1:2)).^2,2)));
            change=sum(xor(a.score_w>0,fine.score_w>0),1);
            rows=[rows;table(waveSeeds(i),raySeeds(i),t,steps(k),nnz(both),rms, ...
                change(1),change(2),change(3),a.closure_rel,a.seconds, ...
                'VariableNames',{'wave_seed','mc_seed','time_s','steps_per_layer','shared_window','rms_um_vs_32', ...
                'changed_window_hits','changed_radius3_hits','changed_radius055_hits','closure_rel','seconds'})]; %#ok<AGROW>
        end
        save(fullfile(out,sprintf('wave%d_frame%d.mat',p.wave_seed,j)),'rays','t','steps','-v7');
        fprintf('Stage 1 wave %d, snapshot %.1f s: %d shared window hits\n',p.wave_seed,t,rows.shared_window(end));
    end
end
gate=5; % µm, one small fraction of the 83.3 µm receiver pixel
pass=all(rows.rms_um_vs_32(rows.steps_per_layer==16)<=gate) && ...
    all(abs(rows.closure_rel)<1e-10) && all(rows.changed_radius3_hits(rows.steps_per_layer==16)==0);
checks.steps_16_gate_um=gate;
checks.pass=pass;
writetable(rows,fullfile(out,'步长收敛.csv'),'Encoding','UTF-8');
write_json(fullfile(out,'验证.json'),checks);
write_json(fullfile(out,'配置.json'),struct('baseline_parameters',p,'wave_seeds',waveSeeds,'mc_seeds',raySeeds,'steps',steps));
f=figure('Visible','off','Color','w');
cleanup=onCleanup(@()close(f)); %#ok<NASGU>
hold on
for i=1:numel(waveSeeds)
    for j=1:p.frames
        keep=rows.wave_seed==waveSeeds(i) & rows.time_s==((j-1)/p.fps) & rows.steps_per_layer<32;
        plot(rows.steps_per_layer(keep),rows.rms_um_vs_32(keep),'o-', ...
            'DisplayName',sprintf('%d / %.1f s',waveSeeds(i),(j-1)/p.fps));
    end
end
yline(gate,'--','DisplayName','5 µm 诊断线');
grid on
xticks([4 8 16]);
xlabel('每层步数（细化参考为 32 步）');
ylabel('共同入窗散射光子的落点 RMS 差（µm）');
legend('Location','best');
exportgraphics(f,fullfile(out,'曲线步长收敛.png'),'Resolution',150);
assert(pass,'阶段一未达到预定步长诊断门槛。');
fprintf('PASS stage 1. Max landing delta at 16 vs 32: %.3g um\n',max(rows.rms_um_vs_32(rows.steps_per_layer==16)));
end

function checks=limiting_cases(p)
p.grid=96; p.layers=20; p.packets=2048; p.fps=25;
nodes=((0:p.grid-1)-p.grid/2)*(p.window_m/p.grid);
reference=uwld_scatter(p,nodes);
analog=ds_trace(p,[],p.mc_seed,4,false);
assert(max(abs(reference.map_w-analog.map_w),[],'all')<1e-16);
assert(max(abs(reference.aperture_w-sum(analog.score_w(:,2:3),1)))<1e-16);
zero=ds_trace(p,zeros(p.grid,p.grid,p.layers),p.mc_seed,4,false);
assert(isequal(analog.status,zero.status) && isequal(analog.order,zero.order));
zeroDelta=max(vecnorm(analog.position_m-zero.position_m,2,2));
assert(zeroDelta<1e-9);
sphere=uwld_scatter_phase(p);
totalMass=sum(diff(sphere.unique_cdf));
assert(abs(totalMass-1)<1e-14 && all(diff(sphere.cdf_mu)>0));

pp=p; pp.absorption=0;
pure=ds_trace(pp,[],p.mc_seed,4,true);
assert(pure.absorbed_w==0 && any(pure.order>0) && abs(pure.closure_rel)<1e-10);
pp.scattering=0;
clean=ds_trace(pp,[],p.mc_seed,4,true);
assert(all(clean.status==1 & clean.order==0) && all(clean.score_w==0,'all') && abs(clean.forward_w-p.input_w)<1e-14);
pp.absorption=p.absorption;
absorb=ds_trace(pp,[],p.mc_seed,4,true);
assert(isequal(clean.position_m,absorb.position_m));
assert(abs(absorb.forward_w-mean(p.input_w*exp(-p.absorption*clean.length_m)))<1e-14);
pp.pointing_series=[0 0 0 0 0; 1 .001 0 0 0];
shift=ds_trace(pp,[],p.mc_seed,4,true,time_s=1);
assert(max(abs(shift.position_m(:,1)-absorb.position_m(:,1)-.001))<1e-12);

pp.pointing_series=[]; pp.velocity_mode='uniform';
w=uwld_wave(pp,[],[1 2]);
assert(isequal(w.phase_rad(:,:,:,1),w.phase_rad(:,:,:,2)));
assert(isequal(w.power_w,uwld_wave(pp).power_w));
constant=reshape(sin(1:pp.layers),1,1,[]);
m=ds_medium(pp,w.phase_rad(:,:,:,1),8);
mOffset=ds_medium(pp,w.phase_rad(:,:,:,1)+constant,8);
pistonDelta=max(abs(m.projected-mOffset.projected),[],'all');
assert(pistonDelta<1e-20);
ray1=ds_trace(pp,w.phase_rad(:,:,:,1),p.mc_seed,8,true);
ray2=ds_trace(pp,w.phase_rad(:,:,:,2),p.mc_seed,8,true,time_s=1/pp.fps);
assert(isequal(ray1.position_m,ray2.position_m));

[gradientError,entrySeparation]=gradient_reference(pp,nodes);
checks=struct('production_analog_map_and_circles',true,'zero_gradient_max_m',zeroDelta, ...
    'mie_direction_mass',totalMass,'pure_scatter_zero_absorbed',true,'no_scatter_no_absorb',true, ...
    'path_absorption',true,'pointing_time_sync',true,'zero_wind_equal_time_rays',true, ...
    'projected_piston_invariance_m',pistonDelta,'reference_gradient_max_landing_error_m',gradientError, ...
    'reentry_test_landing_change_m',entrySeparation);
fprintf('PASS limit cases and independent gradient reference (%.3g m)\n',gradientError);
end

function [errorM,entrySignal]=gradient_reference(p,nodes)
% 中心区生成已知的解析线性 x 投影，独立 ODE 在解析折射率场中积分。
dz=p.distance_m/p.layers;
gradient=1e-4;
[xx,~]=meshgrid(nodes);
phase=repmat(gradient*dz*xx*(2*pi/p.wavelength_m),1,1,p.layers);
m=ds_medium(p,phase,32);
m.projected=m.projected+gradient*dz*mean(nodes); % 对齐参考解析 x 原点。
state=[0,0,.011,0,0,1;.014,0,.09,-.015,0,sqrt(1-.015^2)];
arcs=[4.5;1.15];
[pos,~,~,status]=ds_advance(state(:,1:3),state(:,4:6),arcs,m.L,m);
assert(all(status==0));
ref=zeros(2,3);
opt=odeset('RelTol',2e-11,'AbsTol',1e-13,'MaxStep',dz/256);
for k=1:2
    [~,trajectory]=ode113(@(~,v) analytic_rhs(v,m,gradient),[0,arcs(k)],state(k,:).',opt);
    ref(k,:)=trajectory(end,1:3);
end
errorM=max(vecnorm(ref-pos,2,2));
assert(errorM<.25e-6);
% 先向外传播，随后从支撑区外按一次模拟碰撞后的新方向进入湍流。
[x,~,~,status]=ds_advance([0,0,.04],[.02,0,sqrt(1-.02^2)],.76,m.L,m);
assert(x(1)>m.half && status==0);
newDir=[-.018,0,sqrt(1-.018^2)];
[pos,~,~,status]=ds_advance(x,newDir,.70,m.L,m);
assert(pos(1)<m.core && status==0);
entrySignal=norm(pos-(x+.70*newDir));
assert(entrySignal>1e-7);
end

function dv=analytic_rhs(v,m,gx)
x=v(1); z=v(3); d=v(4:6);
u=mod(z,m.dz)/m.dz;
shape=30*u^2*(1-u)^2;
dzShape=60*u*(1-u)*(1-2*u)/m.dz;
t=min(1,max(0,(abs(x)-m.core)/(m.half-m.core)));
w=(1-t)^2*(1+2*t);
wx=-6*t*(1-t)*sign(x)/(m.half-m.core);
n=m.n0+gx*x*w*shape;
g=[gx*(w+x*wx)*shape;0;gx*x*w*dzShape];
dv=[d;(g-d*(d.'*g))/n];
end

function write_json(file,value)
f=fopen(file,'w','n','UTF-8');
fprintf(f,'%s\n',jsonencode(value,'PrettyPrint',true));
fclose(f);
end
