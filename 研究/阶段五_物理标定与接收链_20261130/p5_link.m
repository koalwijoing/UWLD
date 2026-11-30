function p5_link()
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
project=fileparts(research);
addpath(project);
old=fullfile(research,'阶段四配对功率矩独立验收_20261130','100帧独立扩展','结果');
cfg=jsondecode(fileread(fullfile(root,'冻结协议.json')));
ref=cfg.link;
p=uwld_defaults();
p.grid=cfg.wave_case.grid;
p.frames=1;
p.turbulence=false;
p.nee=false;
p.packets=ref.photons_per_group;
p.mc_count=ref.photon_groups;
p.mc_seed=ref.photon_seed;
p.decision_noise_rms_a=ref.decision_noise_rms_a;
p.noise_model='equivalent';
radii=[p.main_radius_m p.comparison_radius_m];
assert(p.distance_m==cfg.wave_case.distance_m && isequal(radii,cfg.wave_case.aperture_m.'));
receiver=uwld_receiver_settings(p);
dx=p.window_m/p.grid;
x=((0:p.grid-1)-p.grid/2)*dx;
edges=[x-dx/2,x(end)+dx/2];
[X,Y]=meshgrid(x);
g=p.waist_m*sqrt(1+(p.distance_m*p.wavelength_m/(pi*p.water_index*p.waist_m^2))^2);
f=-expm1(-2*(radii/g).^2);
clean=p;
clean.absorption=0;
clean.scattering=0;
clean.mie=false;
wave=uwld_wave(clean);
W=wave.power_w(:,:,1);
sw=sum(W,'all');
cx=sum(X.*W,'all')/sw;
cy=sum(Y.*W,'all')/sw;
width=2*sqrt([sum((X-cx).^2.*W,'all'),sum((Y-cy).^2.*W,'all')]/sw);
ap=zeros(size(radii));
for k=1:numel(radii)
    weight=uwld_disk_cells(x,edges,dx,radii(k),[0,0]);
    ap(k)=sum(W(weight.index).*weight.weight);
end
assert(abs(sw/p.input_w-1)<=ref.energy_relative_error);
assert(all(abs(width/g-1)<=ref.max_wave_width_relative_error));
assert(all(abs(ap./(p.input_w*f)-1)<=ref.max_circle_power_relative_error));
labels=["无吸收";"仅吸收";"弹道消光公式"];
c=[0;p.absorption;p.absorption+p.scattering];
factor=exp(-c*p.distance_m);
actual=ap.*factor; pred=p.input_w*f.*factor;
widthRows=table(labels,c,sw*factor,actual(:,1),actual(:,2),pred(:,1),pred(:,2), ...
    actual(:,1)./pred(:,1)-1,actual(:,2)./pred(:,2)-1,repmat(g,3,1),repmat(width(1),3,1),repmat(width(2),3,1), ...
    'VariableNames',{'case_name','loss_m_inv','window_w','R3_wave_w','R055_wave_w','R3_analytic_w','R055_analytic_w', ...
    'R3_rel_error','R055_rel_error','analytic_width_m','wave_x_width_m','wave_y_width_m'});
save_csv('高斯传播与孔径核验',widthRows);
assert(abs(actual(2,1)/actual(1,1)-exp(-p.absorption*p.distance_m))<=ref.energy_relative_error);

% Exercise the production kernel at a measurable BER before the natural static replay.
q=clean;
q.decision_noise_rms_a=ref.decision_noise_rms_a;
q.noise_model='equivalent';
targetCurrent=3*ref.decision_noise_rms_a;
syntheticW=targetCurrent/(receiver.responsivity_a_w*receiver.coupling);
synthetic=packet(q,radii(1),syntheticW,struct());
test=uwld_cir_replay(synthetic,1,"OOK",ref.bit_rate_bps,ref.bits_static,ref.ber_seed);
theory=.5*erfc(1.5/sqrt(2));
assert(abs(theory-uwld_ook_midpoint_ber(receiver,syntheticW))<=1e-14);
z=(test.ber-theory)/sqrt(theory*(1-theory)/test.bit_count);
assert(abs(z)<=ref.awgn_z_limit);
bits=repmat([0;1],128,1);
sentless=filter(test.tap_power_w,1,bits);
decoded=sentless>=syntheticW/2;
assert(all(decoded==bits));
delayed=q;
delayed.scattering=p.scattering;
delayed.mie=true;
s0=struct('arrivals',{{struct('excess_delay_s',[1.25;2.75]/ref.bit_rate_bps,'power_w',[1;2]*1e-6)}});
probe=uwld_cir_replay(packet(delayed,radii(1),syntheticW,s0),1,"OOK",ref.bit_rate_bps,100,ref.ber_seed);
known=[syntheticW;.75e-6;.75e-6;1.5e-6];
assert(max(abs(probe.tap_power_w(:)-known))<=1e-14*syntheticW);
t0=(0:numel(known)-1)'/ref.bit_rate_bps;
assert(abs(sum(t0.*probe.tap_power_w)/sum(probe.tap_power_w)-probe.mean_delay_s)<1e-20);
tests=table(["single_tap_noiseless";"single_tap_awgn";"fractional_tap_conservation_and_first_moment"], ...
    [numel(bits);test.bit_count;100],[nnz(decoded~=bits);test.bit_errors;NaN], ...
    [0;theory;NaN],[0;test.ber;NaN],[0;z;NaN],true(3,1), ...
    'VariableNames',{'test','bits','errors','theory_ber','observed_ber','z','pass'});
save_csv('CIR与OOK最小回归',tests);
fprintf('PASS static optical and synthetic BER controls. z = %.3f. Starting ordinary MC.\n',z);

s=uwld_scatter(p,x);
assert(all(abs([s.ledger.relative_closure_error])<=ref.energy_relative_error));
cir=cell(1,numel(radii));
r=packet(p,radii,pred(3,:),s);
C=zeros(numel(radii),17);
delays=[];
for k=1:numel(radii)
    out=uwld_cir_replay(r,k,"OOK",ref.bit_rate_bps,ref.bits_static,ref.ber_seed+1);
    cir{k}=out;
    [current,sigma]=uwld_receiver_noise(receiver,out.ballistic_w+out.scattered_w);
    assert(out.scatter_arrivals>0);
    assert(abs(out.scattered_w-s.aperture_w(k))<=ref.energy_relative_error*p.input_w);
    assert(abs(sum(out.tap_power_w)-out.ballistic_w-out.scattered_w)<=ref.energy_relative_error*p.input_w);
    continuous=vertcat(s.arrivals{:,k});
    rawD=vertcat(continuous.excess_delay_s);
    rawP=vertcat(continuous.power_w)/p.mc_count;
    delayP=rawP/sum(rawP);
    [tOrd,order]=sort(rawD);
    cw=cumsum(delayP(order));
    tail99=tOrd(find(cw>=.99,1));
    scatterGroup=s.aperture_by_seed_w(:,k);
    lo=0; hi=1;
    if out.bit_errors>0, lo=betaincinv(.025,out.bit_errors,out.bit_count-out.bit_errors+1); end
    if out.bit_errors<out.bit_count, hi=betaincinv(.975,out.bit_errors+1,out.bit_count-out.bit_errors); end
    C(k,:)=[radii(k),out.ballistic_w,out.scattered_w,out.ballistic_w+out.scattered_w, ...
        out.scatter_arrivals,100*std(scatterGroup)/sqrt(p.mc_count)/mean(scatterGroup), ...
        out.mean_delay_s,out.rms_delay_s,tail99,out.bit_count,out.bit_errors,out.ber,lo,hi, ...
        out.bit_errors==0,10*log10((current/(2*sigma))^2),uwld_ook_midpoint_ber(receiver,out.ballistic_w+out.scattered_w)];
    delays=[delays;[repmat(radii(k),numel(rawD),1),rawD,rawP]]; %#ok<AGROW>
    if out.bit_errors==0
        C(k,14)=-expm1(log(.05)/out.bit_count);
    end
end
save_csv('5m静态CIR与BER',array2table(C,'VariableNames',{'radius_m','ballistic_w','scatter_w','total_on_w', ...
    'scatter_arrivals','scatter_RSE_percent','mean_delay_s','rms_delay_s','scattered_power_p99_delay_s', ...
    'bits','errors','ber','ber_lo95','ber_hi95','one_sided_upper','decision_margin_db','flat_analytic_ber'}));
save_csv('5m散射到达光程权重',array2table(delays,'VariableNames',{'radius_m','excess_delay_s','power_w'}));
save_csv('5m静态MC功率账本',struct2table(s.ledger));

% Slow fading reuses the three frozen 100-frame series and the production OOK function.
each=cell(3,1);
seeds=cfg.wave_case.wave_seeds;
for i=1:numel(seeds)
    a=readtable(fullfile(old,sprintf('序列%d_ABC功率与形态.csv',seeds(i))),'VariableNamingRule','preserve');
    a=a(strcmp(a.case,'C'),:);
    assert(height(a)==100 && isequal(a.frame,(1:100).') && all(a.seed==seeds(i)));
    each{i}=table(repmat("dynamic_joint_centered",200,1),repelem(radii.',100), ...
        [a.R3_W;a.R055_W],repmat(a.seed,2,1),repmat(a.frame,2,1),repmat(a.t_s,2,1),true(200,1), ...
        'VariableNames',{'method','radius_m','power_w','seed','frame','time_s','included'});
end
opts=struct('tx_avg_w',p.input_w/2,'receiver',receiver);
slow=uwld_ook(vertcat(each{:}),p.input_w,opts);
assert(height(slow.rows)==600 && all(slow.summary.frames_used==100));
assert(all(abs(slow.rows.power_on_w-slow.rows.power_w)<=1e-15));
[on,sd]=uwld_receiver_noise(receiver,slow.rows.power_on_w);
slow.rows.decision_margin_db=10*log10((on./(2*sd)).^2);
save_csv('5m慢衰落OOK逐帧',slow.rows);
save_csv('5m慢衰落OOK汇总',slow.summary);
save(fullfile(root,'原始','5m通信与物理验证.mat'),'p','receiver','s','r','test','probe','cir','slow','tests','widthRows','-v7');
fprintf('PASS MATLAB %s: 600 slow-fading points, %d ordinary analog returns across both apertures.\n',version('-release'),sum(C(:,5)));

    function save_csv(name,data)
        writetable(data,fullfile(root,'结果',[name,'.csv']),'Encoding','UTF-8');
    end
end

function r=packet(p,radii,analytic,scatter)
r=struct('parameters',p,'aperture_radii_m',radii,'analytic_ballistic_w',analytic,'scattering',scatter);
end




