function uwld_prepare_confirmed_capture()
% 同批标定基线与两种确认规则，冻结之后再评价独立无光批次。
root = fileparts(mfilename('fullpath'));
out = fullfile(root,'结果','弱光捕获一致性_20261126','calibration');
if ~isfolder(out), mkdir(out); end
manifest = fullfile(out,'frozen.json');
ratios = [0 .35 .50];
methods = ["adaptive","confirmed_035","confirmed_050"];
calibrationSeed = 263501;
validationSeed = 263502;
devSeeds = [638000 716501 716502 726601:726605 736601:736605];
sources = ["uwld_confirmed_capture.m","uwld_confirmation_scores.m", ...
    "uwld_confirmation_evidence.m","uwld_prepare_confirmed_capture.m"];
for k=1:numel(sources)
    digest(k) = struct('file',sources(k),'sha256',sha(fullfile(root,sources(k)))); %#ok<AGROW>
end
if ~isfile(manifest)
    scores = dark_scores(calibrationSeed,ratios);
    gates = zeros(1,numel(ratios));
    for k=1:numel(ratios)
        maxima = sort(max(scores(:,:,k),[],2,'omitnan'),'descend');
        gates(k) = maxima(3)+(maxima(2)-maxima(3))/2;
        if maxima(2)==maxima(3), gates(k)=maxima(2)+eps(maxima(2)); end
        assert(nnz(maxima>=gates(k))<=2);
    end
    write_table(dark_table(scores,methods,ratios,gates,"calibration"), ...
        fullfile(out,'无光门限标定.csv'));
    [dev,prior] = develop(root,devSeeds,methods,ratios,gates);
    write_table(dev,fullfile(out,'开发序列评分.csv'));
    write_table(prior,fullfile(out,'前轮误捕确认诊断.csv'));
    ranking = zeros(2,7);
    for k=2:3
        group = dev.method==methods(k);
        medium = dev(group & dev.dose=="medium",:);
        low = dev(group & dev.dose=="low",:);
        ranking(k-1,:) = [-nnz(medium.first_correct_command_s<=.08+1e-10), ...
            -nnz(low.correct_by_1s),sum(low.wrong_declarations),-nnz(low.correct_by_end), ...
            sum(low.failure_capped_s),ratios(k),k];
    end
    order = array2table(ranking,'VariableNames',{'negative_medium_fast','negative_low_1s', ...
        'low_wrong_declarations','negative_low_end','low_capped_s','ratio','candidate_index'});
    order.method = methods(ranking(:,end)).';
    write_table(order,fullfile(out,'开发候选排序.csv'));
    rank = sortrows(ranking);
    chosen = rank(1,end);
    frozen = struct('selected_method',methods(chosen),'selected_ratio',ratios(chosen), ...
        'selected_threshold',gates(chosen),'baseline_threshold',gates(1), ...
        'all_methods',methods,'all_ratios',ratios,'all_thresholds',gates, ...
        'windows',[1 4 8],'calibration_seed',calibrationSeed,'validation_seed',validationSeed, ...
        'dev_seeds',devSeeds,'substreams',1:200,'blank_poisson_mean_e',12, ...
        'blank_read_noise_sd_e',4,'blank_budget_per_200',2,'fps',25,'frames',100, ...
        'source_sha256',digest, ...
        'selection_rule',"maximize medium correct command by .08s, then low correct by 1s; minimize low wrong declarations, maximize low correct by end, minimize capped delay, prefer smaller ratio", ...
        'frozen_utc',string(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss')));
    tmp = manifest+".tmp";
    fh = fopen(tmp,'w','n','UTF-8'); assert(fh>=0);
    fprintf(fh,'%s\n',jsonencode(frozen,'PrettyPrint',true)); fclose(fh);
    movefile(tmp,manifest);
end
frozen = jsondecode(fileread(manifest));
for k=1:numel(digest)
    assert(strcmpi(digest(k).sha256,frozen.source_sha256(k).sha256),'冻结后源码发生变化。');
end
fprintf("FROZEN %s ratio %.2f threshold %.9f baseline %.9f\n", ...
    frozen.selected_method,frozen.selected_ratio,frozen.selected_threshold,frozen.baseline_threshold);
target = fullfile(out,'独立无光验证.csv');
if ~isfile(target)
    held = dark_scores(frozen.validation_seed,ratios);
    write_table(dark_table(held,methods,ratios,frozen.all_thresholds,"validation"),target);
end
fprintf("DONE confirmation calibration\n");
end

function scores = dark_scores(seed,ratios)
n=108;
x=((1:n)-(n+1)/2)*(.024/144);
cdf=unique(gammainc(12,1:100,'upper'),'stable');
edges=[-inf cdf(cdf<1) inf];
scores=nan(200,100,numel(ratios));
stream=RandStream('mrg32k3a','Seed',seed);
for j=1:200
    stream.Substream=j;
    count=discretize(rand(stream,n,n,100),edges)-1;
    cam=single(count+4*randn(stream,n,n,100));
    e=uwld_confirmation_evidence(cam,x,false);
    for k=1:numel(ratios)
        scores(j,:,k)=max(uwld_confirmation_scores(e,ratios(k)),[],2,'omitnan').';
    end
    if mod(j,40)==0, fprintf("Blank %d %d/200\n",seed,j); end
end
end

function T = dark_table(data,methods,ratios,gates,split)
parts=cell(numel(ratios),1);
for k=1:numel(ratios)
    score=data(:,:,k);
    [has,first]=max(score>=gates(k),[],2);
    first(~has)=NaN;
    parts{k}=table(repmat(split,200,1),(1:200)',repmat(methods(k),200,1), ...
        repmat(ratios(k),200,1),repmat(gates(k),200,1),max(score,[],2,'omitnan'),has,first, ...
        'VariableNames',{'split','substream','method','ratio','threshold','segment_max_z', ...
        'any_false_lock','first_false_frame'});
end
T=vertcat(parts{:});
end

function [dev,prior] = develop(root,seeds,methods,ratios,gates)
dev=table;
prior=table;
priorRoot=fullfile(root,'结果','弱光自适应捕获_20261126');
priorFrozen=jsondecode(fileread(fullfile(priorRoot,'calibration','frozen.json')));
for seed=seeds
    for dose=["low","medium"]
        [camera,axis_m,t,truth]=dev_input(root,seed,dose);
        bound=5*mean(diff(axis_m));
        for k=1:numel(ratios)
            g=uwld_confirmed_capture(camera,axis_m,t,ratios(k),gates(k));
            if k==1
                old=uwld_adaptive_capture(camera,axis_m,t,[1 4 8],gates(k));
                assert(isequal(old.status,g.status) && max(abs(old.commands_m-g.commands_m),[],'all')<1e-12);
            end
            if seed==seeds(1)
                short=uwld_confirmed_capture(camera(:,:,1:25),axis_m,t(1:25),ratios(k),gates(k));
                assert(isequaln(g.commands_m(1:25,:),short.commands_m) && isequaln(g.status(1:25),short.status));
            end
            assert(isequaln(g.commands_m(2:end,:),fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
            good=g.declared & vecnorm(g.measurements_m-truth,2,2)<=bound;
            issued=[false;cummax(good(1:end-1))] & vecnorm(g.commands_m-truth,2,2)<=bound;
            f1=find(good,1); t1=NaN; tCommand=NaN; capped=4;
            if isempty(f1), f1=NaN; else, t1=t(f1); capped=t1; end
            command=find(issued,1);
            if ~isempty(command), tCommand=t(command); end
            drow=table(seed,dose,methods(k),ratios(k),gates(k),f1,t1,tCommand, ...
                any(good & t<=1),any(good),nnz(g.declared & ~good),capped,'VariableNames', ...
                {'seed','dose','method','ratio','threshold','first_correct_frame','first_correct_s', ...
                'first_correct_command_s','correct_by_1s','correct_by_end','wrong_declarations','failure_capped_s'});
            dev=[dev;drow]; %#ok<AGROW>
        end
        if ismember(seed,[736604 736605]) && dose=="low"
            old=uwld_adaptive_capture(camera,axis_m,t,priorFrozen.selected_windows(:).',priorFrozen.adaptive_threshold);
            e=uwld_confirmation_evidence(camera,axis_m);
            errorPx=vecnorm(old.measurements_m-truth,2,2)/e.pitch_m;
            events=find(old.declared & errorPx>5);
            assert(~isempty(events));
            for f=events.'
                window=old.evidence_window(f);
                j=find(e.windows==window,1);
                for k=2:numel(ratios)
                    minHalf=min(e.first_half_z(f,j),e.last_half_z(f,j));
                    score=e.peaks(f,j);
                    consistent=window==1 || minHalf>=ratios(k)*score;
                    row=table(seed,f,t(f),window,errorPx(f),score,e.first_half_z(f,j), ...
                        e.last_half_z(f,j),minHalf/score,ratios(k),consistent,gates(k), ...
                        consistent && score>=gates(k),'VariableNames', ...
                        {'seed','frame','time_s','window','error_px','total_z','first_half_z','last_half_z', ...
                        'min_half_ratio','required_ratio','pass_ratio','threshold','pass_both'});
                    prior=[prior;row]; %#ok<AGROW>
                end
            end
        end
    end
end
end

function [camera,x,t,truth] = dev_input(root,seed,dose)
if seed>=726601
    assert(seed<=736605);
    if seed>=736601, name='弱光自适应捕获_20261126'; else, name='弱光多帧捕获_20261126'; end
    path=fullfile(root,'结果',name,'blind',"seed"+seed+"_"+dose,'观测与结果.mat');
    a=load(path,'camera_e','camera_axis_m','time_s','truth_xy_m');
    camera=a.camera_e; x=a.camera_axis_m; t=a.time_s; truth=a.truth_xy_m;
elseif seed>=716501
    path=fullfile(root,'结果','弱光跟踪验证_20261125',"holdout_"+seed+"_offset_"+dose,'相机与跟踪.mat');
    a=load(path,'camera_e','camera_axis_m','obs');
    camera=a.camera_e; x=a.camera_axis_m; t=a.obs.time_s; truth=[a.obs.truth_x_m,a.obs.truth_y_m];
else
    path=fullfile(root,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38');
    runs=uwld_load_results(path);
    r=runs{1};
    ix=(37:252)+24; iy=(37:252)-18;
    x=reshape(r.x_m(ix),1,[]); x=x-mean(x);
    y=reshape(r.x_m(iy),1,[]); y=y-mean(y);
    assert(max(abs(x-y))<1e-12);
    crop=r.waves{1}.ballistic_map_w(iy,ix,:)+r.scattering.map_w(iy,ix);
    t=r.time_s(:);
    camera=zeros(108,108,numel(t),'single'); truth=zeros(numel(t),2);
    cx=(x(1:2:end)+x(2:2:end))/2;
    c=struct('seed',seed,'level',6,'dose',dose,'noise_enabled',true);
    for f=1:numel(t)
        p=crop(:,:,f); mass=sum(p,'all');
        truth(f,:)=[sum(p,1)*x',sum(p,2)'*y']/mass;
        half=p(1:2:end,1:2:end)+p(2:2:end,1:2:end)+p(1:2:end,2:2:end)+p(2:2:end,2:2:end);
        obs=uwld_localize(half,cx,c,f);
        camera(:,:,f)=single(obs.image_e);
    end
    x=cx;
end
end

function write_table(T,path)
temporary=path+".tmp.csv";
writetable(T,temporary,'Encoding','UTF-8');
movefile(temporary,path,'f');
end

function digest = sha(path)
md=java.security.MessageDigest.getInstance('SHA-256');
f=fopen(path,'rb'); assert(f>=0);
clean=onCleanup(@()fclose(f)); %#ok<NASGU>
md.update(fread(f,Inf,'*uint8'));
digest=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2)',1,[]));
end
