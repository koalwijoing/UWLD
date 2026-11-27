function uwld_prepare_capture()
% 仅处理已用开发种子与两组独立背景。本机已有冻结文件时仅读取并补齐缺失的背景核验。
root = fileparts(mfilename('fullpath'));
out = fullfile(root,'结果','弱光多帧捕获_20261126','calibration');
if ~isfolder(out), mkdir(out); end
frozen = fullfile(out,'frozen.json');
K = [1 2 4]; n=108; fps=25; frames=100;
if ~isfile(frozen)
    [scoresCal,streamsCal] = dark_scores(263301,K,n,frames);
    sorted = sort(max(scoresCal,[],2,'omitnan'),1);
    top = reshape(sorted(end,:,:),1,[]);
    second = reshape(sorted(end-1,:,:),1,[]);
    thresholds = second + (top-second)/2;
    thresholds(top==second) = top(top==second)+eps(top(top==second));
    cal = dark_table(scoresCal,streamsCal,thresholds,K,"calibration");
    writetable(cal,fullfile(out,'无光门限标定.csv'),'Encoding','UTF-8');
    seeds = [638000 716501 716502];
    dev = table;
    framesDev = table;
    for seed=seeds
        for dose=["low","medium"]
            [camera,axis_m,t,truth] = dev_camera(root,seed,dose);
            for j=1:4
                lengths = [K 1]; gates = [thresholds 5.5];
                g = uwld_multiframe_capture(camera,axis_m,t,lengths(j),gates(j));
                err = hypot(g.measurements_m(:,1)-truth(:,1),g.measurements_m(:,2)-truth(:,2))/mean(diff(axis_m));
                ok = g.declared & err<=5;
                first = find(ok,1);
                censored = 4; f1=NaN; t1=NaN;
                if ~isempty(first), censored=t(first); f1=first; t1=t(first); end
                names=["calibrated","calibrated","calibrated","historical"];
                drow = table(seed,dose,names(j),lengths(j),gates(j),f1,t1,any(ok & t<=1),any(ok), ...
                    nnz(g.declared & ~ok),censored,'VariableNames', ...
                    {'seed','dose','gate','K','threshold','first_correct_frame','first_correct_s', ...
                    'correct_by_1s','correct_by_end','wrong_declarations','capped_first_s'});
                dev=[dev;drow]; %#ok<AGROW>
                key=repmat(drow(:,1:5),frames,1);
                obs=table((1:frames)',t,g.status,g.declared,g.confidence_z,err,ok, ...
                    'VariableNames',{'frame','time_s','state','declared','used_score','candidate_error_px','correct_declaration'});
                framesDev=[framesDev;[key,obs]]; %#ok<AGROW>
                if j==4
                    old=uwld_guarded_tracker(camera,axis_m,t);
                    assert(isequal(g.status,old.status) && max(abs(g.commands_m-old.commands_m),[],'all')<1e-12);
                end
                short=uwld_multiframe_capture(camera(:,:,1:25),axis_m,t(1:25),lengths(j),gates(j));
                assert(isequaln(g.commands_m(1:25,:),short.commands_m) && ...
                    isequaln(g.status(1:25),short.status) && isequaln(g.commands_m(2:end,:), ...
                    fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
            end
        end
    end
    writetable(dev,fullfile(out,'开发序列评分.csv'),'Encoding','UTF-8');
    writetable(framesDev,fullfile(out,'开发逐帧捕获.csv'),'Encoding','UTF-8');
    rank = zeros(2,4);
    for j=2:3
        d = dev(dev.dose=="low" & dev.K==K(j),:);
        rank(j-1,:)=[-sum(d.correct_by_1s),-sum(d.correct_by_end),sum(d.capped_first_s),K(j)];
    end
    rank = sortrows(rank);
    chosen=rank(1,end);
    protocol = struct('K',K,'thresholds',thresholds,'baseline_threshold',thresholds(1), ...
        'selected_K',chosen,'selected_threshold',thresholds(K==chosen),'historical_K',1, ...
        'historical_threshold',5.5,'tracking_threshold',5.5,'calibration_stream_seed',263301, ...
        'validation_stream_seed',263302,'substreams',1:100,'frames_per_sequence',frames,'fps',fps, ...
        'background_poisson_mean',12,'read_noise_e_sd',4,'dark_grid',[n n],'dev_seeds',seeds, ...
        'ranking',"low dose: maximize correct by 1s, then by end, minimize sum of time capped at 4s, prefer shorter K", ...
        'calibration',"per window K midpoint of the highest two 100-frame-segment maxima; one expected training segment above threshold; ties are raised", ...
        'frozen_utc',string(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss')), ...
        'sha256_capture',sha(fullfile(root,'uwld_multiframe_capture.m')), ...
        'sha256_evidence',sha(fullfile(root,'uwld_capture_evidence.m')), ...
        'sha256_preparation',sha(fullfile(root,'uwld_prepare_capture.m')));
    tmp = frozen+".tmp"; write_json(tmp,protocol); movefile(tmp,frozen);
end
protocol = jsondecode(fileread(frozen));
assert(strcmp(protocol.sha256_capture,sha(fullfile(root,'uwld_multiframe_capture.m'))) && ...
    strcmp(protocol.sha256_evidence,sha(fullfile(root,'uwld_capture_evidence.m'))), ...
    '冻结后算法源码已改变，应建独立实验版本。');
fprintf('FROZEN K=%d, threshold=%.8f, baseline=%.8f\n', ...
    protocol.selected_K,protocol.selected_threshold,protocol.baseline_threshold);
nullFile=fullfile(out,'独立无光验证.csv');
if ~isfile(nullFile)
    [scoresTest,streamsTest] = dark_scores(protocol.validation_stream_seed,K,n,frames);
    valid = dark_table(scoresTest,streamsTest,protocol.thresholds(:)',K,"validation");
    tmp = fullfile(out,'独立无光验证.tmp.csv');
    writetable(valid,tmp,'Encoding','UTF-8'); movefile(tmp,nullFile);
end
end

function [scores,seqs] = dark_scores(seed,K,n,F)
% 同一背景段对全部K配对。Poisson(12) 逆CDF与 N(0,4²) 加和，单精度与相机归档一致。
axis_m = ((1:n)-(n+1)/2)*(0.024/144);
cdf = gammainc(12,1:100,'upper');
edges = [-inf unique(cdf(cdf<1),'stable') inf];
seqs=(1:100)'; scores=nan(numel(seqs),F,numel(K));
stream=RandStream('mrg32k3a','Seed',seed);
for j=1:numel(seqs)
    stream.Substream=seqs(j);
    counts = discretize(rand(stream,n,n,F),edges)-1;
    camera = single(counts+4*randn(stream,n,n,F));
    e=uwld_capture_evidence(camera,axis_m,K,false);
    scores(j,:,:)=reshape(e.peaks,1,F,[]);
    if mod(j,20)==0, fprintf('DARK %d %d/%d\n',seed,j,numel(seqs)); end
end
end

function T = dark_table(scores,seqs,gates,K,split)
T=table;
for j=1:numel(K)+1
    h=j;
    name="calibrated";
    if j>numel(K), h=1; gate=5.5; name="historical"; else, gate=gates(j); end
    s=scores(:,:,h);
    alarm=s>=gate;
    [present,first]=max(alarm,[],2);
    first(~present)=NaN;
    m=numel(seqs);
    chunk=table(repmat(split,m,1),seqs,repmat(name,m,1),repmat(K(h),m,1),repmat(gate,m,1), ...
        max(s,[],2,'omitnan'),logical(present),first,'VariableNames', ...
        {'split','substream','gate','K','threshold','segment_max_z','any_false_lock','first_false_frame'});
    T=[T;chunk]; %#ok<AGROW>
end
end

function [cam,x,t,truth]=dev_camera(root,seed,dose)
base = fullfile(root,'结果','弱光跟踪验证_20261125');
if seed~=638000
    a=load(fullfile(base,"holdout_"+seed+"_offset_"+dose,'相机与跟踪.mat'), ...
        'camera_e','camera_axis_m','obs');
    cam=a.camera_e; x=a.camera_axis_m; t=a.obs.time_s; truth=[a.obs.truth_x_m,a.obs.truth_y_m];
    return
end
runs=uwld_load_results(fullfile(root,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38'));
r=runs{1}; t=r.time_s(:); ix=(37:252)+24; iy=(37:252)-18;
x=double(r.x_m(ix)); x=x(:)'-mean(x); y=double(r.x_m(iy)); y=y(:)'-mean(y);
assert(max(abs(x-y))<1e-12);
crop=r.waves{1}.ballistic_map_w(iy,ix,:)+r.scattering.map_w(iy,ix);
cam=zeros(108,108,numel(t),'single'); truth=zeros(numel(t),2);
cx=(x(1:2:end)+x(2:2:end))/2;
c = struct('seed',seed,'level',6,'dose',dose,'noise_enabled',true);
for f=1:numel(t)
    p=crop(:,:,f); mass=sum(p,'all');
    truth(f,:)=[sum(p,1)*x',sum(p,2)'*y']/mass;
    h=p(1:2:end,1:2:end)+p(2:2:end,1:2:end)+p(1:2:end,2:2:end)+p(2:2:end,2:2:end);
    obs=uwld_localize(h,cx,c,f); cam(:,:,f)=single(obs.image_e);
end
x=cx;
end

function digest=sha(path)
md=java.security.MessageDigest.getInstance('SHA-256');
f=fopen(path,'rb'); assert(f>=0); c=onCleanup(@()fclose(f));
md.update(fread(f,Inf,'*uint8')); digest=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2)',1,[]));
end
function write_json(path,value)
f=fopen(path,'w','n','UTF-8'); assert(f>=0); c=onCleanup(@()fclose(f));
fprintf(f,'%s\n',jsonencode(value,'PrettyPrint',true));
end
