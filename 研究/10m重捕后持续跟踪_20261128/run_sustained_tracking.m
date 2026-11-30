function run_sustained_tracking(secondary)
if nargin<1, secondary=false; end
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'frozen'),'-begin');
q = jsondecode(fileread(fullfile(root,'协议.json')));
source = strtrim(fileread(fullfile(root,'frozen','案例路径_10m.txt')));
A = load(fullfile(source,'仿真结果.mat'),'runs');
if iscell(A.runs), r = A.runs{1}; else, r = A.runs; end
s = r.scattering.map_w;
receiver = uwld_receiver_settings(r.parameters);
assert(abs(receiver.decision_noise_rms_a-q.noise_uA*1e-6)<eps);
pw = 2*sqrt(2)*receiver.decision_noise_rms_a*erfcinv(2*q.power_threshold_ideal_ook_ber) ...
    /(receiver.responsivity_a_w*receiver.coupling);
methods = ["local16" "broad16"];
trackers = {@uwld_expanded_centroid,@uwld_broad_peak_centroid};
seeds = [q.development_wave_seed;q.wave_seeds(:)];
scenarioIndices = 1:2;
output = root;
if secondary
    seeds = q.wave_seeds(:);
    scenarioIndices = 2;
    output = fullfile(root,'双光斑压力');
    if ~isfolder(output), mkdir(output); end
end
assert(isempty(intersect(q.wave_seeds,[646120:646122 646230:646232 r.wave_seeds(:).'])));
historic = readtable(fullfile(root,'frozen','前轮轨迹.csv'),'TextType','string','Encoding','UTF-8');
trace = cell(numel(seeds),2);
scores = cell(numel(seeds),2);
late = cell(numel(seeds),1);
for w=1:numel(seeds)
    k = seeds(w);
    cohort = "independent";
    folder = root;
    if k==q.development_wave_seed
        cohort = "development";
        folder = 'E:/UWLD/研究/10m重捕定位改进_20261128';
    end
    v = load(fullfile(folder,sprintf('波动_%d.mat',k)));
    assert(v.meta.seed==k && max(abs(v.x_m-r.x_m))<1e-15 && max(abs(v.edge_m-r.edges_m))<1e-15);
    for j=scenarioIndices
        d = uwld_reacquisition_frames(v,s,q,j==2,pw,secondary);
        scenario = "natural";
        if j==2, scenario = "stress"; end
        N = numel(d.frame0);
        t = table(repmat(k,N,1),repmat(cohort,N,1),repmat(scenario,N,1),d.frame0,d.time_s, ...
            d.eligible,d.dark,d.truth(:,1),d.truth(:,2), ...
            'VariableNames',{'seed','cohort','scenario','frame0','time_s','eligible','dark','truth_x_m','truth_y_m'});
        power = zeros(N,2);
        error_m = NaN(N,2);
        states = strings(N,2);
        response = cell(1,2);
        clip = cell(1,2);
        for m=1:2
            [command,state,limited,z,est] = uwld_test_guarded_control(d.camera_e,d.camera_axis_m, ...
                d.time_s,v.edge_m,q.radii_mm(1)*1e-3,trackers{m});
            assert(isequaln(d.score,z));
            prefix = uwld_test_guarded_control(d.camera_e(:,:,1:65),d.camera_axis_m,d.time_s(1:65), ...
                v.edge_m,q.radii_mm(1)*1e-3,trackers{m});
            assert(isequal(command(1:65,:),prefix));
            assert(all(vecnorm(diff(command),2,2)<=0.025*diff(d.time_s)+1e-12));
            p = integrate_3mm(d.maps_w,v.x_m,v.edge_m,command,q.radii_mm(1)*1e-3);
            assert(all(p(d.dark)==0));
            if k==q.development_wave_seed && m==1
                ref=historic(historic.wave_seed==k & historic.scenario==scenario,:);
                assert(isequal(d.frame0,ref.frame0) && ...
                    max(abs(command(:,1)-ref.r16_command_x_m))<1e-12 && ...
                    max(abs(p-ref.r16_power_R3mm_w))<1e-15);
            end
            power(:,m)=p;
            states(:,m)=state;
            error_m(:,m)=vecnorm(command-d.truth,2,2);
            id=methods(m);
            t.(id+"_measurement_x_m")=est(:,1);
            t.(id+"_measurement_y_m")=est(:,2);
            t.(id+"_command_x_m")=command(:,1);
            t.(id+"_command_y_m")=command(:,2);
            t.(id+"_error_m")=error_m(:,m);
            t.(id+"_power_w")=p;
            t.(id+"_state")=state;
            clip{m}=limited;
        end
        trace{w,j}=t;
        use=d.eligible;
        lit=use & ~d.dark;
        o=uwld_replay_ook(power,d.frame0,k,use,q.fps,r.parameters.input_w,receiver);
        l=uwld_replay_ook_ldpc(power,d.frame0,k,use,q.fps,r.parameters.input_w,q.code_rate,receiver);
        for m=1:2
            response{m}=table(k,cohort,scenario,methods(m),nnz(use),sqrt(mean(error_m(lit,m).^2)), ...
                mean(power(lit,m)),nnz(lit & power(:,m)<pw),o.total_errors(m),o.total_payload_bits, ...
                l.total_errors_ldpc(m),l.config.info_bits,l.codeword_failures(m),l.config.codewords, ...
                'VariableNames',{'seed','cohort','scenario','method','frames','pointing_rms_m','mean_lit_w', ...
                'lit_low_power','ook_errors','ook_bits','ldpc_errors','info_bits','bad_codewords','codewords'});
        end
        scores{w,j}=vertcat(response{:});
        if j==2
            late{w}=sustained(d,q,cohort,k,methods,states,error_m,power,clip,pw);
        end
        fprintf('SUSTAINED_PAIR %d %s\n',k,scenario);
    end
end
selectedTrace=trace(:,scenarioIndices);
selectedScores=scores(:,scenarioIndices);
T=vertcat(selectedTrace{:});
L=vertcat(late{:});
C=vertcat(selectedScores{:});
writetable(T,fullfile(output,'逐帧指令与接收功率.csv'),'Encoding','UTF-8');
writetable(L,fullfile(output,'持续重捕统计.csv'),'Encoding','UTF-8');
writetable(C,fullfile(output,'接收逐种子.csv'),'Encoding','UTF-8');
[G,R]=findgroups(C(:,{'cohort','scenario','method'}));
for name=["frames","ook_errors","ook_bits","ldpc_errors","info_bits","bad_codewords","codewords","lit_low_power"]
    R.(name)=splitapply(@sum,C.(name),G);
end
R.pointing_rms_m=sqrt(splitapply(@mean,C.pointing_rms_m.^2,G));
R.ook_ber=R.ook_errors./R.ook_bits;
R.ldpc_ber=R.ldpc_errors./R.info_bits;
writetable(R,fullfile(output,'配对汇总.csv'),'Encoding','UTF-8');
fprintf('SUSTAINED_NUMERIC_PASS\n');
draw_traces(T,q,output,q.reacquire_tolerance_camera_px*2*mean(diff(r.x_m))*1e3);
fprintf('SUSTAINED_FIGURE_SAVED\n');
end

function p=integrate_3mm(maps,x,edges,cmd,r)
p=zeros(size(maps,3),1);
dx=mean(diff(x));
for f=1:numel(p)
    mask=uwld_disk_cells(x,edges,dx,r,cmd(f,:));
    assert(~isempty(mask.index));
    image=maps(:,:,f);
    p(f)=sum(mask.weight.*image(mask.index));
end
end

function T=sustained(d,q,cohort,seed,methods,states,err,power,clip,pw)
r0=q.long_loss_frame0_inclusive(end)+1;
f=find(d.frame0>=r0);
target=q.reacquire_tolerance_camera_px*d.camera_pitch_m;
first=NaN(1,2);
firstP=first;
for m=1:2
    first(m)=first_run(err(f,m)<=target,q.reacquire_dwell_frames);
    firstP(m)=first_run(power(f,m)>=pw,q.reacquire_dwell_frames);
end
% Assess additional excursions on the same frames after both are initially recovered.
tail=[];
if all(isfinite(first)), tail=f(max(first)+1+q.reacquire_dwell_frames:end); end
rows=cell(1,2);
obs=find(d.dark)+1;  % next commands reflect states after processing dark observations
for m=1:2
    bad=err(tail,m)>target;
    e=diff([false;bad;false]);
    starts=find(e==1);
    lengths=find(e==-1)-starts;
    failures=nnz(lengths>=3);
    badCount=nnz(bad);
    if isempty(tail), failures=NaN; badCount=NaN; end
    rows{m}=table(seed,cohort,methods(m),first(m),firstP(m),numel(tail),badCount,failures, ...
        max([0;lengths]),nnz(power(tail,m)<pw),nnz(clip{m}(f)), ...
        nnz(ismember(states(obs,m),["acquire","update","reacquire"])), ...
        'VariableNames',{'seed','cohort','method','initial_recovery_lag_frames','initial_power_lag_frames', ...
        'matched_post_recovery_frames','post_geometry_above','post_loss_events3','post_longest_excursion_frames', ...
        'post_low_power','limited_after_return','dark_false_locks'});
end
T=vertcat(rows{:});
end

function lag=first_run(ok,dwell)
idx=find(conv(double(ok(:)),ones(dwell,1),'valid')==dwell,1);
lag=NaN;
if ~isempty(idx), lag=idx-1; end
end

function draw_traces(T,q,root,tolerance_mm)
fig=figure('Visible','off','Position',[10 10 1200 760]);
cleanup=onCleanup(@()close(fig));
set(fig,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
L=tiledlayout(fig,2,2,'Padding','compact','TileSpacing','compact');
title(L,'长失光回光后的指向误差');
r0=q.long_loss_frame0_inclusive(end)+1;
seeds=unique(T.seed,'stable');
for k=seeds(:).'
    a=nexttile(L);
    v=T(T.seed==k & T.scenario=="stress" & T.frame0>=r0,:);
    t=1000*(v.frame0-r0)/q.fps;
    plot(a,t,v.local16_error_m*1e3,'Color',[.72 .28 .2],'LineWidth',1.2,'DisplayName','原 16 像素');
    hold(a,'on'); grid(a,'on');
    plot(a,t,v.broad16_error_m*1e3,'Color',[.05 .44 .40],'LineWidth',1.4,'DisplayName','宽尺度定中心');
    yline(a,tolerance_mm,'k--','HandleVisibility','off');
    caption='独立';
    if k==q.development_wave_seed, caption='开发'; end
    title(a,sprintf('%d · %s',k,caption)); xlabel(a,'回光后时间 (ms)'); ylabel(a,'指向误差 (mm)');
    if k==seeds(1), legend(a,'Location','northeast'); end
end
exportgraphics(fig,fullfile(root,'重捕后的持续指向误差.png'),'Resolution',135);
end
