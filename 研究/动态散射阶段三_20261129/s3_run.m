function s3_run(which)
out=fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)));
addpath(fullfile(fileparts(out),'动态散射阶段一二_20261129'));
p=uwld_defaults();
p.grid=288;
p.layers=160;
p.frames=2;
p.fps=1.25;
p.packets=8192;
p.nee=false;
p.wave_count=1;
p.mc_count=1;
if which==0
    s3_halo_run(out,p);
    return
end
assert(ismember(which,[1,2]));
p.wave_seed=637999+which;
outerSeed=651100+which;
mcSeeds=651200+(2*which-1:2*which);
caseNames=["native24","joined24","joined48","joined96","beta44_48","beta43_48"];
support=[.012,.012,.024,.048,.024,.024];
profiles=[1,1,1,1,2,3];
minSteps=16;
w=uwld_wave(p,[],1:2);
for j=1:2
    t=w.phase_time_s(j);
    phase=w.phase_rad(:,:,:,j);
    timer=tic;
    [parent,meta]=s3_outer(p,phase,outerSeed,t);
    native=ds_medium(p,phase,minSteps);
    native.grid_half=native.half;
    native.profile=1;
    common=native;
    common.projected=parent;
    common.n=meta.grid;
    common.grid_half=meta.width_m/2;
    common.dx=meta.dx_m;
    statistics=s3_field_stats(p,native,common);
    fprintf('Wave %d t=%.1f: parent field finished in %.1f s, projection residual %.3g m.\n', ...
        p.wave_seed,t,toc(timer),meta.native_core_projected_error_m);
    for i=1:numel(caseNames)
        m=common;
        if i==1
            m=native;
        end
        m.half=support(i);
        m.core=support(i)-.004;
        m.profile=profiles(i);
        for seed=mcSeeds
            timer=tic;
            c=cputime;
            r=s3_trace(p,[],seed,minSteps,true,time_s=t,method="hybrid",medium=m);
            cpu_s=cputime-c;
            wall_s=toc(timer);
            assert(abs(r.closure_rel)<1e-10);
            caseName=caseNames(i);
            trace=struct('rows',r,'time_s',t,'mc_seed',seed,'config',p, ...
                'case_name',caseName,'support_half_m',support(i),'profile',profiles(i), ...
                'field_meta',meta,'cpu_s',cpu_s,'wall_s',wall_s);
            name=sprintf('wave%d_f%d_%s_%d.mat',p.wave_seed,j,caseName,seed);
            path=fullfile(out,'剖面与覆盖',name);
            assert(~isfile(path),'历史运行文件存在。');
            save(path,'trace','-v7');
            fprintf('wave %d f%d %s seed %d, %.3g uW in R3, %.2f s wall\n', ...
                p.wave_seed,j,caseName,seed,sum(r.score_w(:,2))*1e6,wall_s);
        end
    end
    save(fullfile(out,'剖面与覆盖',sprintf('field_stats_%d_f%d.mat',p.wave_seed,j)),'statistics','p','meta','t','-v7');
    clear parent common m
end
end

function v=s3_field_stats(p,native,common)
% 公共区的三维剖面统计由二维投影和轴向函数解析积分得到。
dx=native.dx;
coord=(-p.grid/2:p.grid/2-1)*dx;
inside=abs(coord)<=.008;
a=native.projected(inside,inside,:);
range=find(abs((-common.n/2:common.n/2-1)*dx)<=.008);
b=double(common.projected(range,range,:));
assert(max(abs(a-b),[],'all')<1e-14);
u=linspace(0,1,4097);
F=[30*u.^2.*(1-u).^2;140*u.^3.*(1-u).^3;60*u.^3.*(1-u).^2];
dF=[60*u.*(1-u).*(1-2*u);420*u.^2.*(1-u).^2.*(1-2*u);60*u.^2.*(1-u).*(3-5*u)];
normF=trapz(u,F,2);
assert(max(abs(normF-1))<=1e-10);
dz=native.dz;
amp=trapz(u,F.^2,2);
grad=trapz(u,dF.^2,2);
lateralStructure=zeros(3,2);
separation=round([.0008,.002,.004]/dx);
for k=1:3
    s=separation(k);
    lateralStructure(k,:)=[mean((a(1+s:end,:,:)-a(1:end-s,:,:)).^2,'all'), ...
        mean((a(:,1+s:end,:)-a(:,1:end-s,:)).^2,'all')];
end
lags=[0 .25 .5 .75];
corr=zeros(3,4);
for j=1:numel(lags)
    shift=round(lags(j)*(numel(u)-1));
    corr(:,j)=trapz(u(1:end-shift),F(:,1:end-shift).*F(:,1+shift:end),2)./amp;
end
v=struct('projected_core_rms_m',sqrt(mean(a.^2,'all')), ...
    'relative_axial_lags',lags,'same_layer_zero_extended_correlation',corr, ...
    'profile_integrals',normF,'axial_energy_factor',amp,'axial_gradient_energy_factor',grad, ...
    'core_delta_n_rms',sqrt(mean(a.^2,'all')*amp)/dz, ...
    'core_dz_gradient_rms_m_inv',sqrt(mean(a.^2,'all')*grad)/dz^2, ...
    'separation_m',separation*dx,'projected_structure_x_y_m2',lateralStructure, ...
    'common_core_max_delta_m',max(abs(a-b),[],'all'));
end

function s3_halo_run(out,p)
opt=p;
opt.grid=96;
opt.layers=20;
opt.frames=1;
opt.packets=512;
w=uwld_wave(opt,[],1);
x=ds_trace(opt,w.phase_rad,652010,8,true,method="hybrid");
y=s3_trace(opt,w.phase_rad,652010,8,true,method="hybrid");
assert(max(abs(x.score_w-y.score_w),[],'all')<1e-16 && max(abs(x.map_w-y.map_w),[],'all')<1e-16);
assert(isequal(x.order,y.order));
fprintf('PASS phase-2 exact-physics regression of scores and map.\n');
p.frames=1;
p.wave_seed=638000;
w=uwld_wave(p,[],1);
designs=["iid8","iid32","product32"];
for seed=652101:652103
    for d=1:3
        K=[8,32,32];
        types=["iid","iid","product"];
        timer=tic;
        c=cputime;
        r=s3_trace(p,w.phase_rad,seed,16,true,method="hybrid",cone_directions=K(d),angular_design=types(d));
        cpu_s=cputime-c;
        wall_s=toc(timer);
        config=p;
        design=designs(d);
        filename=fullfile(out,'光晕专项',sprintf('%s_%d.mat',design,seed));
        assert(~isfile(filename),'历史运行文件存在。');
        save(filename,'r','design','seed','config','K','types','d','cpu_s','wall_s','-v7');
        fprintf('Halo %s seed %d, %.1f s, window %.3g uW\n',design,seed,wall_s,sum(r.score_w(:,1))*1e6);
    end
end
end
