function replay100
here=fileparts(mfilename('fullpath')); project=fileparts(fileparts(here)); addpath(project);
src=fullfile(project,'结果','UWLD_20261203_145635_180_tpc4297181_0727_4be6_98e4_f05215ced627');
runs=uwld_load_results(src); r=runs{1}; p=r.parameters;
assert(p.distance_m==100 && r.aperture_radii_m==.01 && p.bit_rate==1e6 && p.frames==100);
s=uwld_current_replay_data(r,1,"medium",[],IncludeProtected=true);
powers=[s.power_w(:,:,1),s.protected.power_w(:,1)];
valid=[s.included_by_method(:,:,1),s.protected.included];
names=["fixed","previous","velocity","protected"];
eligible=s.frame0>=2;
common=eligible & all(valid,2);
primary=eligible & valid(:,1) & valid(:,4);
idx=find(primary); [~,order]=sort(powers(idx,1)); low=false(size(primary));
low(idx(order(1:ceil(numel(idx)/10))))=true;
fixed=uwld_centered_aperture_power(r,1,.01);
assert(max(abs(fixed-powers(:,1)))<1e-13);
frames=table; summary=table;
for j=1:4
    use=eligible & valid(:,j);
    o=uwld_replay_ook(powers(:,j),s.frame0,s.seed,use,s.fps,s.input_w,p);
    assert(o.payload_bits==39872 && o.total_errors==sum(o.errors(use)));
    if j==1,ref=o; else
        both=ref.included & o.included;
        assert(isequal(ref.preview.tx_bit(:,both),o.preview.tx_bit(:,both)));
    end
    T=table(repmat(names(j),numel(use),1),s.frame0,s.frame0+1,s.time_s,eligible,use,common,primary,low,...
        powers(:,j)*1e3,o.errors,o.ber,o.threshold_a*1e6,'VariableNames',{'method','frame0','display_frame','time_s','eligible','valid','common4','primary_pair','fixed_low','power_on_mW','errors','ber','threshold_uA'});
    frames=[frames;T]; %#ok<AGROW>
    masks=[use,use & common,use & primary,use & low]; labels=["own","common4","primary_available","fixed_low_available"];
    for k=1:4
        g=masks(:,k); if ~any(g),continue;end
        [mn,ix]=min(T.power_on_mW(g)); ids=find(g); B=nnz(g)*o.payload_bits; E=sum(o.errors(g));
        S=table(names(j),labels(k),nnz(g),B,E,E/B,nnz(o.ber(g)>3e-3),mn,T.display_frame(ids(ix)),mean(T.power_on_mW(g)),...
            'VariableNames',{'method','cohort','frames','bits','errors','ber','above_target','min_mW','min_display_frame','mean_mW'});
        summary=[summary;S]; %#ok<AGROW>
    end
end
writetable(frames,fullfile(here,'逐帧回放.csv')); writetable(summary,fullfile(here,'分组统计.csv'));
disp(summary); fprintf('fixed residual vs exported metrics (uW) max %.6f\n',1e6*max(abs(fixed-r.waves{1}.metrics.aperture1_joint_w)));
end
