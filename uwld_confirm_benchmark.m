function uwld_confirm_benchmark(seeds,freezeFile)
% 按同一相机观测、孔径和接收机设置对比含空间一致性确认的弱光捕获。
arguments
    seeds (1,:) double {mustBeInteger,mustBePositive} = 746601:746605
    freezeFile (1,1) string = ""
end
root = fileparts(mfilename('fullpath'));
study = fullfile(root,'结果','弱光捕获一致性_20261126');
formal = string(fullfile(study,'calibration','frozen.json'));
if freezeFile=="", freezeFile=formal; end
blind = ismember(seeds,746601:746605);
assert(~isempty(seeds) && numel(unique(seeds))==numel(seeds) && ...
    all(blind | ismember(seeds,[638000 716501 716502 726601:726605 736601:736605])));
assert(~any(blind) || freezeFile==formal,'盲测只能读取正式冻结配置。');
assert(isfile(freezeFile),'需要先生成冻结配置。');
c = jsondecode(fileread(freezeFile));
assert(all(isfinite([c.baseline_threshold c.selected_threshold c.selected_ratio])) && ...
    all([c.baseline_threshold c.selected_threshold]>1) && c.selected_ratio>0,'冻结参数超出有效范围。');
fingerprint = file_sha256(freezeFile);
if any(blind)
    assert(~isempty(c.source_sha256),'正式配置缺少源码指纹。');
    for i=1:numel(c.source_sha256)
        item = c.source_sha256(i);
        current = file_sha256(fullfile(root,item.file));
        assert(strcmpi(item.sha256,current),'源码指纹不符：%s',item.file);
    end
end
for j=1:numel(seeds)
    seed = seeds(j);
    if blind(j)
        source = fullfile(study,'inputs',"seed"+seed);
        output = fullfile(study,'blind');
    else
        source = past_source(root,seed);
        output = fullfile(tempdir,'uwld_confirm_scoring_qa',fingerprint);
    end
    runs = uwld_load_results(source);
    r = runs{1};
    assert(r.wave_seeds(1)==seed && numel(r.time_s)==100 && r.parameters.fps==25 && ...
        r.parameters.grid==288 && r.parameters.distance_m==10 && r.parameters.subharmonic_levels==6);
    r = offset_view(r);
    for dose=["low","medium"]
        dest = fullfile(output,"seed"+seed+"_"+dose);
        completion = fullfile(dest,'完成.sha256');
        if isfile(completion)
            assert(strcmp(strtrim(fileread(completion)),fingerprint), ...
                '结果目录包含另一份冻结配置：%s',dest);
            assert(all(isfile(fullfile(dest,["首次捕获.csv","逐帧判读.csv","逐帧通信.csv", ...
                "孔径汇总.csv","观测与结果.mat"]))));
            fprintf('SKIP completed seed %d %s\n',seed,dose);
            continue
        end
        if ~isfolder(dest), mkdir(dest); end
        score_sequence(r,c,dose,dest,freezeFile,fingerprint,source);
        fid = fopen(completion,'w');
        assert(fid>=0);
        fprintf(fid,'%s\n',fingerprint);
        fclose(fid);
        fprintf('SCORED seed %d %s\n',seed,dose);
    end
end
end

function source = past_source(root,seed)
archive = fullfile(root,'结果');
if seed==638000
    source = fullfile(archive,'UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38');
elseif seed<726601
    source = fullfile(archive,'弱光跟踪验证_20261125','inputs',"seed"+seed);
elseif seed<736601
    source = fullfile(archive,'弱光多帧捕获_20261126','inputs',"seed"+seed);
else
    source = fullfile(archive,'弱光自适应捕获_20261126','inputs',"seed"+seed);
end
end

function r = offset_view(r)
% 延用上一轮裁窗。216 个原生像素重分箱为 108 个相机像素。
idx = 37:252;
ix = idx+24;
iy = idx-18;
axis0 = r.x_m(:).';
dx = mean(diff(axis0));
origin = [mean(axis0(ix)) mean(axis0(iy))];
assert(max(abs(origin-[.002 -.0015])) < dx*1e-8);
r.x_m = axis0(ix)-origin(1);
assert(max(abs(axis0(iy)-origin(2)-r.x_m)) < dx*1e-8);
r.edges_m = [r.x_m-dx/2 r.x_m(end)+dx/2];
r.parameters.window_m = numel(ix)*dx;
r.parameters.grid = numel(ix);
r.scattering.map_w = r.scattering.map_w(iy,ix);
r.waves{1}.ballistic_map_w = r.waves{1}.ballistic_map_w(iy,ix,:);
r.aperture_radii_m = [];
end

function score_sequence(r,c,dose,dest,freezeFile,fingerprint,source)
d = uwld_current_replay_data(r,1,dose,[.003 .00055]);
methods = ["adaptive","confirmed"];
windows = {[1 4 8],[1 4 8]};
ratios = [0 c.selected_ratio];
counts = cellfun(@max,windows);
thresholds = [c.baseline_threshold c.selected_threshold];
camera_e = d.camera_e;
camera_axis_m = d.camera_axis_m;
truth_xy_m = d.truth_xy_m;
time_s = d.time_s;
F = numel(time_s);
pitch = mean(diff(camera_axis_m));
assert(all(isfinite(truth_xy_m),'all') && size(camera_e,1)==108);
framesByMethod = cell(1,numel(methods));
summaryByMethod = cell(size(framesByMethod));
commands = zeros(F,2,numel(methods)+1);
for m=1:numel(methods)
    g = uwld_confirmed_capture(camera_e,camera_axis_m,time_s,ratios(m),thresholds(m));
    assert(isequaln(g.commands_m(2:end,:),fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
    assert(all(g.commands_m(1,:)==0) && isequal(g.declared(:),ismember(g.status(:),["acquire","reacquire"])));
    assert(all(ismember(g.evidence_window(g.declared),windows{m})));
    assert(all(find(g.declared)>=g.evidence_window(g.declared)));
    trackers(m) = g; %#ok<AGROW>
    commands(:,:,m) = g.commands_m;
    key = table(d.seed,dose,methods(m),counts(m),thresholds(m), ...
        'VariableNames',{'seed','dose','method','K','threshold'});
    [summaryByMethod{m},framesByMethod{m}] = score_capture(key,g,truth_xy_m,time_s,pitch);
end
first = vertcat(summaryByMethod{:});
frames = vertcat(framesByMethod{:});
[link,aperture] = score_link(r,d,commands,[methods,"fixed"],[counts NaN],[thresholds NaN]);
cfg = struct('freeze_path',freezeFile,'freeze_sha256',fingerprint,'source_folder',string(source), ...
    'seed',d.seed,'dose',dose,'radii_m',d.radii_m,'fps',d.fps,'windows',{windows}, ...
    'thresholds',thresholds,'ratios',ratios,'methods',methods,'receiver_origin_m',[.002 -.0015], ...
    'first_frame_noise_seed_passed_to_replay',d.seed+1100000,'loss_threshold_px',5, ...
    'capture_deadline_s',1,'shared_fov_m',.018,'all_frames_scored',true);
writetable(first,fullfile(dest,'首次捕获.csv'),'Encoding','UTF-8');
writetable(frames,fullfile(dest,'逐帧判读.csv'),'Encoding','UTF-8');
writetable(link,fullfile(dest,'逐帧通信.csv'),'Encoding','UTF-8');
writetable(aperture,fullfile(dest,'孔径汇总.csv'),'Encoding','UTF-8');
save(fullfile(dest,'观测与结果.mat'),'camera_e','camera_axis_m','truth_xy_m','time_s', ...
    'trackers','cfg','first','frames','link','aperture','-v7');
end

function [summary,frames] = score_capture(key,g,truth,time,pitch)
t = time-time(1);
F = numel(t);
candidateError = hypot(g.measurements_m(:,1)-truth(:,1),g.measurements_m(:,2)-truth(:,2))/pitch;
commandError = hypot(g.commands_m(:,1)-truth(:,1),g.commands_m(:,2)-truth(:,2))/pitch;
assert(all(isfinite(candidateError(g.declared))));
yes = g.declared & candidateError<=5;
no = g.declared & ~yes;
% 先有正确声明，再将后续实际指令的距离纳入定位评价。
correctIssued = [false;cummax(yes(1:end-1))] & commandError<=5;
[fd,td] = first_event(g.declared,t);
[fc,tc] = first_event(yes,t);
[ff,tf] = first_event(no,t);
[fi,ti] = first_event(correctIssued,t);
firstWindow = NaN;
if isfinite(fd), firstWindow=g.evidence_window(fd); end
correctWindow = NaN;
if isfinite(fc), correctWindow=g.evidence_window(fc); end
falseAfter = nnz(no & (1:F).' > fc);
cleanSuccess = isfinite(fc) && fd==fc && tc<=1;
summary = [key,table(fd,td,fc,tc,ff,tf,any(no) && (isnan(fc) || ff<fc), ...
    any(yes & t<=1),~any(yes),fi,ti,nnz(yes),nnz(no),F,firstWindow,correctWindow, ...
    falseAfter,cleanSuccess, ...
    'VariableNames',{'first_decl_frame','first_decl_s','first_correct_frame','first_correct_s', ...
    'first_false_frame','first_false_s','wrong_before_correct','success_1s','never_correct', ...
    'first_correct_command_frame','first_correct_command_s','correct_declarations','false_declarations', ...
    'frames','first_decl_K','first_correct_K','false_after_first_correct','clean_success_1s'})];
frames = [repmat(key,F,1),table((1:F).',t,truth(:,1),truth(:,2), ...
    g.estimates_m(:,1),g.estimates_m(:,2),g.measurements_m(:,1),g.measurements_m(:,2), ...
    g.commands_m(:,1),g.commands_m(:,2),g.declared,yes,no,g.status,g.confidence_z, ...
    candidateError,commandError,correctIssued,g.evidence_window,g.selected_half_scores_z(:,1), ...
    g.selected_half_scores_z(:,2), ...
    'VariableNames',{'frame','time_s','true_x_m','true_y_m','estimate_x_m','estimate_y_m', ...
    'candidate_x_m','candidate_y_m','command_x_m','command_y_m','declared','correct_decl','false_decl', ...
    'state','confidence_z','candidate_error_px','pointing_error_px','effective_correct_command','evidence_K', ...
    'first_half_z','last_half_z'})];
end

function [frame,delay] = first_event(mask,time_s)
frame = find(mask,1);
if isempty(frame), frame=NaN; delay=NaN; else, delay=time_s(frame); end
end

function [link,aperture] = score_link(r,d,cmd,methods,counts,thresholds)
F = numel(d.time_s);
M = numel(methods);
frame = (1:F).';
axis_m = r.x_m(:).';
dx = mean(diff(axis_m));
pitch = mean(diff(d.camera_axis_m));
err = cmd-d.truth_xy_m;
pointError = reshape(hypot(err(:,1,:),err(:,2,:)),F,M)/pitch;
assert(all(isfinite(pointError),'all'));
links = cell(numel(d.radii_m),M);
summaries = cell(size(links));
for a=1:numel(d.radii_m)
    rad = d.radii_m(a);
    P = nan(F,M);
    for f=1:F
        W = r.waves{1}.ballistic_map_w(:,:,f)+r.scattering.map_w;
        for m=1:M
            disk = uwld_disk_cells(axis_m,r.edges_m,dx,rad,cmd(f,:,m));
            if ~isempty(disk.index), P(f,m)=sum(W(disk.index).*disk.weight); end
        end
    end
    assert(max(abs(P(:,end)-d.power_w(:,1,a)))<1e-14*d.input_w);
    assert(all(P(isfinite(P))>=0) && all(isfinite(P(1,:))));
    valid = isfinite(P);
    common = all(valid,2);
    [errors,b] = score_ook(P,d,valid);
    for m=1:M
        key = table(d.seed,d.dose,methods(m),counts(m),thresholds(m),rad, ...
            'VariableNames',{'seed','dose','method','K','threshold','radius_m'});
        keep = valid(:,m);
        outside = ~keep;
        lost = pointError(:,m)>5 | outside;
        links{a,m} = [repmat(key,F,1),table(frame,d.time_s,cmd(:,1,m),cmd(:,2,m), ...
            pointError(:,m),outside,lost,keep,common,P(:,m),errors(:,m),keep*b,errors(:,m)/b, ...
            'VariableNames',{'frame','time_s','command_x_m','command_y_m','pointing_error_px', ...
            'outside_window','lost','ber_included','common','power_w','errors','payload_bits','ber'})];
        n1 = nnz(keep);
        n2 = nnz(common);
        ownErrors = sum(errors(keep,m));
        commonErrors = sum(errors(common,m));
        summaries{a,m} = [key,table(F,nnz(outside),nnz(lost),prctile(pointError(:,m),95), ...
            n1,mean(P(keep,m)),n1*b,ownErrors,ownErrors/(n1*b), ...
            n2,mean(P(common,m)),n2*b,commonErrors,commonErrors/(n2*b), ...
            'VariableNames',{'frames','outside_frames','lost_frames','p95_pointing_error_px', ...
            'own_frames','own_mean_power_w','own_bits','own_errors','own_ber', ...
            'common_frames','common_mean_power_w','common_bits','common_errors','common_ber'})];
    end
end
link = vertcat(links{:});
aperture = vertcat(summaries{:});
end

function [errors,b] = score_ook(P,d,valid)
% 首帧独立随机流与上一轮一致。随后各算法共用对应帧的导频、数据比特和噪声。
errors = nan(size(P));
initial = uwld_replay_ook(P(1,:),1,d.seed+1100000,true,d.fps,d.input_w);
errors(1,:) = reshape(initial.total_errors,1,[]);
b = initial.payload_bits;
[masks,~,members] = unique(valid(2:end,:).','rows');
for group=1:size(masks,1)
    use = [false;masks(group,:).'];
    if any(use)
        cols = find(members==group);
        o = uwld_replay_ook(P(:,cols),d.frame0,d.seed,use,d.fps,d.input_w);
        errors(use,cols) = o.errors(use,:);
    end
end
assert(isequal(isfinite(errors),valid) && all(errors(valid)<=b));
end

function hash = file_sha256(path)
file = fopen(path,'rb');
assert(file>=0,'打不开用于校验的文件：%s',path);
closeFile = onCleanup(@() fclose(file));
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(fread(file,Inf,'*uint8'));
hash = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end
