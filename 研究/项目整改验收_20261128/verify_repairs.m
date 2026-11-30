function verify_repairs
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root,'-begin');
addpath(fullfile(fileparts(out),'各向异性与Málaga验收_20261128'));

p = uwld_defaults();
p.grid=48; p.frames=2; p.layers=160;
for model = ["nikishov","kolmogorov","von_karman"]
    p.turbulence_spectrum = char(model);
    for q = [0 3 6]
        p.subharmonic_levels=q;
        old = baseline_wave(p);
        new = uwld_wave(p);
        assert(isequal(old.power_w,new.power_w),'Legacy phase screen changed.');
    end
end
p.turbulence_spectrum='nikishov';
p.anisotropy_ratio=3;
p.eddy_tilt_deg=40;
for sampling = ["center","area"]
    p.spectral_cell_sampling = char(sampling);
    p.spectrum_normalization='volume';
    a=uwld_wave(p);
    g=a.spectrum_parameters.geometry;
    assert(g.psd_multiplier==3);
    p.spectrum_normalization='screen';
    scaled=p; scaled.chi_t=p.chi_t*3/g.projected_ratio;
    b=uwld_wave(scaled);
    assert(max(abs(a.power_w-b.power_w),[],'all')<1e-12*p.input_w);
end
assert(abs(uwld_turbulence_geometry(struct('anisotropy_ratio',.5,'eddy_transverse_scale',2, ...
    'spectrum_normalization','volume')).psd_multiplier-4)<1e-14);
plain=uwld_defaults();
plain.grid=96; plain.frames=4; plain.layers=20; plain.mie=false;
profile=plain;
profile.phase_profile=[0 plain.chi_t plain.epsilon;1 plain.chi_t plain.epsilon];
assert(isequal(uwld_wave(plain).power_w,uwld_wave(profile).power_w));
plain.turbulence=false;
plain.pointing_series=[0 0 0 0 0;.12 .0004 -.0003 .00015 0];
shift=uwld_wave(plain);
[X,Y]=meshgrid(shift.x_m);
actual=[sum(shift.power_w(:,:,4).*X,'all'),sum(shift.power_w(:,:,4).*Y,'all')]/plain.input_w;
assert(norm(actual-[.0004+plain.distance_m*tan(.00015),-.0003])<2e-6);
fprintf('PASS 9 baseline wave cases, 2D / 3D normalization, area sampling, along-path profile, time-varying pointing\n');

c=uwld_receiver_settings(struct('noise_model','physical','bit_rate',5e5, ...
    'pilot_bits',32,'background_power_w',5e-6,'dark_current_a',1e-9, ...
    'apd_gain',3,'apd_excess_factor',2));
[on,zero,one,split]=uwld_receiver_noise(c,1e-5);
assert(on>0 && one>zero && abs(one^2-zero^2-split.signal_a2)<1e-24);
f=(0:5)'; gain=1e-6*(1+f);
bits=uwld_replay_ook(gain,f,777,[],25,1e-3,c);
assert(bits.payload_bits==19968);
ldpc=uwld_replay_ook_ldpc(gain,f,777,[],25,1e-3,'1/2',c);
assert(ldpc.config.codewords==1 && isfinite(ldpc.total_ber_ldpc));
d=dir(fullfile(root,'结果','UWLD_20261125_195750*'));
saved=uwld_load_results(fullfile(d(1).folder,d(1).name));
old=uwld_receiver_session(saved{1},1,"medium");
assert(nnz(old.included)==96 && old.ook.total_payload_bits==3827712);
assert(isequal(old.ook.total_errors(:),[1565384;1555405;1569290]));
fprintf('PASS physical OOK/LDPC and exact archival BER regression, 96 frames\n');
clear saved old

p=uwld_defaults();
p.grid=96; p.layers=20; p.frames=12;
p.distance_m=2; p.mc_count=2; p.packets=16384; p.nee=false;
p.particle_distribution=[.8e-6 .4;1.3e-6 .6];
p.bubble_fraction=.05;
p.bubble_diameter_m=20e-6;
phase=uwld_scatter_phase(p);
assert(abs(2*pi*trapz(phase.mu,phase.phase_per_sr)-1)<1e-12);
tab=p;
tab.phase_kind='measured'; tab.bubble_fraction=0;
tab.petzold_table=[0 3;45 1;90 .1;180 .01]; % 刻意构造的归一化测试夹具
assert(abs(uwld_scatter_phase(tab).cdf(end)-1)<1e-15);
tab.phase_kind='petzold';
petzold = uwld_scatter_phase(tab);
backward = interp1(petzold.mu,petzold.cdf,0);
assert(backward>.016 && backward<.021);
r=uwld_run(p);
r_petzold=uwld_run(tab);
assert(strcmp(r_petzold.scattering.sphere.model,'petzold'));
assert(max(abs([r_petzold.scattering.ledger.relative_closure_error]))<1e-12);
scatter_data=table(["Mie mixture";"Petzold"],[r.scattering.aperture_w(1); ...
    r_petzold.scattering.aperture_w(1)],[r.scattering.aperture_w(2); ...
    r_petzold.scattering.aperture_w(2)],[r.scattering.sphere.g;r_petzold.scattering.sphere.g], ...
    'VariableNames',{'model','R3_aperture_scattered_w','R055_aperture_scattered_w','g'});
writetable(scatter_data,fullfile(out,'相函数接收功率对照.csv'));
transfer=uwld_cir_replay(r,1,"2-PPM",2e8,1000);
assert(transfer.scatter_arrivals>0 && transfer.rms_delay_s>0);
assert(abs(sum(transfer.tap_power_w)-transfer.ballistic_w-transfer.scattered_w)<1e-15);
assert(abs(transfer.scattered_w-r.scattering.aperture_w(1))<1e-15);
assert(isfield(r.source_version.files_sha256,'uwld_scatter_phase'));
fprintf('PASS Mie size distribution, bubble mixture, measured-table phase, power-preserving stationary CIR\n');

track=uwld_compare_tracking(r);
assert(height(track.summary)==8 && any(track.summary.method=="uwld_guarded_tracker"));
fixture_parent=string(tempname());
mkdir(fixture_parent);
set_env=r.parameters;
set_env.mie=false; set_env.turbulence=false; set_env.frames=3;
aaa=struct('distance_m',{2,3});
second=uwld_batch_run(set_env,aaa,fullfile(fixture_parent,'batch'));
third=uwld_batch_run(set_env,aaa,fullfile(fixture_parent,'batch'),@(~,~) []);
assert(isequaln(second,third) && height(second)==4);
case1=uwld_load_results(second.case_folder(1));
assert(case1{1}.parameters.distance_m==2);
dataset=uwld_export_dataset(r,fixture_parent);
files=dir(fullfile(dataset,'run*.mat'));
sequence=load(fullfile(files(1).folder,files(1).name));
assert(size(sequence.camera_e,3)==12 && strcmp(sequence.metadata.split,'development'));
assert(all(diff(sequence.y_m)<0) && all(any(sequence.visible_mask,[1 2])));
assert(isfield(sequence.metadata,'source_version'));
writetable(table((0:24)'*.04,linspace(1e-7,2e-7,25)', ...
    'VariableNames',{'time_s','power_w'}),fullfile(fixture_parent,'power.csv'));
writetable(table([0;1;1],[1;1;1],'VariableNames',{'tx_bit','rx_bit'}), ...
    fullfile(fixture_parent,'bits.csv'));
logs=uwld_import_measurement(fixture_parent);
assert(logs.ber==1/3 && height(logs.power)==25);
video=VideoWriter(fullfile(fixture_parent,'camera.avi'),'Motion JPEG AVI');
video.Quality=100;
open(video);
image=zeros(32,48,'uint8');
image(12:14,20:22)=220;
writeVideo(video,repmat(image,1,1,3));
writeVideo(video,repmat(image,1,1,3));
close(video);
logs=uwld_import_measurement(fixture_parent);
assert(height(logs.camera)==2 && all(logs.camera.detected));
assert(all(abs(logs.camera.center_col0-20)<1) && all(abs(logs.camera.center_row0-12)<1));
fprintf('PASS tracking, dataset, restartable batch, real-data CSV and version roundtrip\n');
fprintf('Smoke fixtures: %s\n',fixture_parent);

rng(649057);
signal=randg(6,220,1)/6.*randg(3,220,1)/3;
interval=uwld_malaga_intervals(signal,3,20,1);
assert(isequal(size(interval.limits),[2 3]) && all(isfinite(interval.limits),'all'));
fprintf('PASS Málaga moving-block interval, %d replicates\n',interval.valid_replicates);
end
