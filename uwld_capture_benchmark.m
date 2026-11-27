function uwld_capture_benchmark(seeds,freezeFile)
% 对冻结的首次捕获方法做偏轴10 m盲测，全部帧从冷启动起保留。
% 单种子调用示例：uwld_capture_benchmark(726601)
arguments
    seeds (1,:) double {mustBeInteger,mustBePositive} = 726601:726605
    freezeFile (1,1) string = ""
end
root = fileparts(mfilename('fullpath'));
study = fullfile(root,'结果','弱光多帧捕获_20261126');
frozen = fullfile(study,'calibration','frozen.json');
if freezeFile=="", freezeFile=string(frozen); end
isBlind = ismember(seeds,726601:726605);
assert(numel(unique(seeds))==numel(seeds) && all(isBlind | ismember(seeds,[638000 716501 716502])));
assert(~any(isBlind) || freezeFile==string(frozen),'盲测只读取正式冻结文件。');
assert(isfile(freezeFile),'尚未生成冻结配置。');
c = jsondecode(fileread(freezeFile));
assert(any(c.selected_K==[2 4]) && all(isfinite([c.baseline_threshold c.selected_threshold])));
for j=1:numel(seeds)
    seed=seeds(j);
    if isBlind(j)
        source = fullfile(study,'inputs',"seed"+seed);
        baseOut = fullfile(study,'blind');
    elseif seed==638000
        source = fullfile(root,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38');
        baseOut = fullfile(tempdir,'uwld_acquisition_scoring_qa');
    else
        source = fullfile(root,'结果','弱光跟踪验证_20261125','inputs',"seed"+seed);
        baseOut = fullfile(tempdir,'uwld_acquisition_scoring_qa');
    end
    runs = uwld_load_results(source);
    r = runs{1};
    assert(r.wave_seeds(1)==seed && numel(r.time_s)==100 && r.parameters.fps==25 && ...
        r.parameters.grid==288 && r.parameters.distance_m==10 && r.parameters.subharmonic_levels==6);
    r = offset_view(r);
    for dose = ["low","medium"]
        dest = fullfile(baseOut,"seed"+seed+"_"+dose);
        score_sequence(r,c,dose,dest,freezeFile);
        fprintf('Scored seed %d %s\n',seed,dose);
    end
end
end

function r = offset_view(r)
% 取与上一轮相同的108像素相机窗口；原生场裁窗后按实际数据面积积分。
idx=37:252; ix=idx+24; iy=idx-18;
axis0=r.x_m(:).'; dx=mean(diff(axis0));
origin=[mean(axis0(ix)) mean(axis0(iy))];
assert(max(abs(origin-[.002 -.0015])) < dx*1e-8);
r.x_m=axis0(ix)-origin(1);
assert(max(abs(axis0(iy)-origin(2)-r.x_m)) < dx*1e-8);
r.edges_m=[r.x_m-dx/2 r.x_m(end)+dx/2];
r.parameters.window_m=numel(ix)*dx;
r.parameters.grid=numel(ix);
r.scattering.map_w=r.scattering.map_w(iy,ix);
r.waves{1}.ballistic_map_w=r.waves{1}.ballistic_map_w(iy,ix,:);
r.aperture_radii_m=[]; % 原归档固定圆孔在实验室原点
end

function score_sequence(r,c,dose,dest,freezeFile)
if ~isfolder(dest), mkdir(dest); end
d=uwld_current_replay_data(r,1,dose,[.003 .00055]);
methods=["historical_single","calibrated_single","selected_multi"];
ks=[1 1 c.selected_K]; thresholds=[5.5 c.baseline_threshold c.selected_threshold];
camera_e=d.camera_e; camera_axis_m=d.camera_axis_m; truth_xy_m=d.truth_xy_m;
time_s=d.time_s; F=numel(time_s);
pitch=mean(diff(camera_axis_m)); idx=(1:F).'; t=time_s-time_s(1);
assert(all(isfinite(truth_xy_m),'all') && size(camera_e,1)==108);
frameBlocks=cell(1,3); firstBlocks=cell(1,3); commands=zeros(F,2,4);
for m=1:3
    g=uwld_multiframe_capture(camera_e,camera_axis_m,time_s,ks(m),thresholds(m));
    assert(isequaln(g.commands_m(2:end,:),fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
    assert(all(g.commands_m(1,:)==0) && isequal(g.declared(:),ismember(g.status(:),["acquire","reacquire"])));
    assert(all(~g.declared(1:ks(m)-1)));
    trackers(m)=g; %#ok<AGROW>
    commands(:,:,m)=g.commands_m;
    key=table(d.seed,dose,methods(m),ks(m),thresholds(m),...
        'VariableNames',{'seed','dose','method','K','threshold'});
    candidateError=hypot(g.measurements_m(:,1)-truth_xy_m(:,1),g.measurements_m(:,2)-truth_xy_m(:,2))/pitch;
    commandError=hypot(g.commands_m(:,1)-truth_xy_m(:,1),g.commands_m(:,2)-truth_xy_m(:,2))/pitch;
    assert(all(isfinite(candidateError(g.declared))));
    yes=g.declared & candidateError<=5; no=g.declared & ~yes;
    % 指向正确还须已有正确声明在更早一帧生效；初始机械位置偶然靠近光心不算捕获。
    correctIssued=[false;cummax(yes(1:end-1))] & commandError<=5;
    [fd,td]=first_event(g.declared,t);
    [fc,tc]=first_event(yes,t);
    [ff,tf]=first_event(no,t);
    [fi,ti]=first_event(correctIssued,t);
    firstBlocks{m}=[key,table(fd,td,fc,tc,ff,tf,any(no) && (isnan(fc) || ff<fc),...
        any(yes & t<=1),~any(yes),fi,ti,nnz(yes),nnz(no),F, ...
        'VariableNames',{'first_decl_frame','first_decl_s','first_correct_frame','first_correct_s', ...
        'first_false_frame','first_false_s','wrong_before_correct','success_1s','never_correct', ...
        'first_correct_command_frame','first_correct_command_s','correct_declarations','false_declarations','frames'})];
    frameBlocks{m}=[repmat(key,F,1),table(idx,t,truth_xy_m(:,1),truth_xy_m(:,2),...
        g.estimates_m(:,1),g.estimates_m(:,2),g.measurements_m(:,1),g.measurements_m(:,2), ...
        g.commands_m(:,1),g.commands_m(:,2),g.declared,yes,no,g.status,g.confidence_z,candidateError,commandError,correctIssued, ...
        'VariableNames',{'frame','time_s','true_x_m','true_y_m','estimate_x_m','estimate_y_m', ...
        'candidate_x_m','candidate_y_m','command_x_m','command_y_m','declared','correct_decl','false_decl', ...
        'state','confidence_z','candidate_error_px','pointing_error_px','effective_correct_command'})];
end
first=vertcat(firstBlocks{:}); frames=vertcat(frameBlocks{:});
[link,aperture]=score_link(r,d,commands,[methods,"fixed"],[ks NaN],[thresholds NaN]);
cfg=struct('freeze_path',freezeFile,'seed',d.seed,'dose',dose,'radii_m',d.radii_m,'fps',d.fps, ...
    'K',ks,'thresholds',thresholds,'methods',methods,'receiver_origin_m',[.002 -.0015], ...
    'first_frame_noise_seed_passed_to_replay',d.seed+1100000,'loss_threshold_px',5, ...
    'capture_deadline_s',1,'shared_fov_m',.018,'all_frames_scored',true);
writetable(first,fullfile(dest,'首次捕获.csv'),'Encoding','UTF-8');
writetable(frames,fullfile(dest,'逐帧判读.csv'),'Encoding','UTF-8');
writetable(link,fullfile(dest,'逐帧通信.csv'),'Encoding','UTF-8');
writetable(aperture,fullfile(dest,'孔径汇总.csv'),'Encoding','UTF-8');
save(fullfile(dest,'观测与结果.mat'),'camera_e','camera_axis_m','truth_xy_m','time_s','trackers','cfg','first','frames','link','aperture','-v7');
end

function [frame,delay]=first_event(mask,time_s)
frame=find(mask,1);
if isempty(frame), frame=NaN; delay=NaN; else, delay=time_s(frame); end
end

function [link,aperture]=score_link(r,d,cmd,methods,ks,thresholds)
F=numel(d.time_s); M=numel(methods);
frame=(1:F).'; axis=r.x_m(:).'; dx=mean(diff(axis));
pitch=mean(diff(d.camera_axis_m)); err=cmd-d.truth_xy_m;
pointError=reshape(hypot(err(:,1,:),err(:,2,:)),F,M)/pitch;
assert(all(isfinite(pointError),'all'));
links=cell(numel(d.radii_m),M); summaries=cell(size(links));
for a=1:numel(d.radii_m)
    rad=d.radii_m(a); P=NaN(F,M);
    for f=1:F
        W=r.waves{1}.ballistic_map_w(:,:,f)+r.scattering.map_w;
        for m=1:M
            disk=uwld_disk_cells(axis,r.edges_m,dx,rad,cmd(f,:,m));
            if ~isempty(disk.index), P(f,m)=sum(W(disk.index).*disk.weight); end
        end
    end
    assert(max(abs(P(:,end)-d.power_w(:,1,a)))<1e-14*d.input_w);
    assert(all(P(isfinite(P))>=0) && all(isfinite(P(1,:))));
    valid=isfinite(P); common=all(valid,2); errors=NaN(F,M);
    % 原回放从零基帧1开始。冷启动帧0单用预设偏移随机流，其他帧/方法沿用历史种子。
    initial=uwld_replay_ook(P(1,:),1,d.seed+1100000,true,d.fps,d.input_w);
    errors(1,:)=reshape(initial.total_errors,1,M);
    [masks,~,members]=unique(valid(2:end,:).','rows');
    for group=1:size(masks,1)
        use=[false; masks(group,:).']; cols=find(members==group);
        if any(use)
            o=uwld_replay_ook(P(:,cols),d.frame0,d.seed,use,d.fps,d.input_w);
            errors(use,cols)=o.errors(use,:);
        end
    end
    b=initial.payload_bits;
    assert(all(isfinite(errors)==valid,'all') && all(errors(valid)<=b));
    for m=1:M
        key=table(d.seed,d.dose,methods(m),ks(m),thresholds(m),rad,...
            'VariableNames',{'seed','dose','method','K','threshold','radius_m'});
        keep=valid(:,m); outside=~keep;
        lost=pointError(:,m)>5 | outside;
        links{a,m}=[repmat(key,F,1),table(frame,d.time_s,cmd(:,1,m),cmd(:,2,m), ...
            pointError(:,m),outside,lost,keep,common,P(:,m),errors(:,m),keep*b,errors(:,m)/b, ...
            'VariableNames',{'frame','time_s','command_x_m','command_y_m','pointing_error_px', ...
            'outside_window','lost','ber_included','common','power_w','errors','payload_bits','ber'})];
        n1=nnz(keep); n2=nnz(common);
        sums=[sum(errors(keep,m)),sum(errors(common,m))];
        summaries{a,m}=[key,table(F,nnz(outside),nnz(lost),prctile(pointError(:,m),95), ...
            n1,mean(P(keep,m)),n1*b,sums(1),sums(1)/(n1*b),n2,mean(P(common,m)),n2*b,sums(2),sums(2)/(n2*b), ...
            'VariableNames',{'frames','outside_frames','lost_frames','p95_pointing_error_px', ...
            'own_frames','own_mean_power_w','own_bits','own_errors','own_ber', ...
            'common_frames','common_mean_power_w','common_bits','common_errors','common_ber'})];
    end
end
link=vertcat(links{:}); aperture=vertcat(summaries{:});
end
