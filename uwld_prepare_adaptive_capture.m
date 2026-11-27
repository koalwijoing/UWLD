function uwld_prepare_adaptive_capture()
% 用既有有光数据完成开发冻结，并用单独无光批次验证整段误捕。
root = fileparts(mfilename('fullpath'));
out = fullfile(root,'结果','弱光自适应捕获_20261126','calibration');
if ~isfolder(out), mkdir(out); end
manifest = fullfile(out,'frozen.json');
calSeed = 263401;
testSeed = 263402;
windows = {1,4,[1 4],[1 8],[1 4 8],1,4};
method = ["calibrated_single","calibrated_four","adaptive_1_4","adaptive_1_8","adaptive_1_4_8",...
    "historical_single","historical_four"];
symbols = ["1","4","1+4","1+8","1+4+8","1","4"];
sources = ["uwld_adaptive_capture.m","uwld_adaptive_evidence.m","uwld_prepare_adaptive_capture.m"];
for i=1:numel(sources)
    digest(i) = struct('file',sources(i),'sha256',sha(fullfile(root,sources(i)))); %#ok<AGROW>
end
if ~isfile(manifest)
    data = dark_scores(calSeed);
    gates = zeros(1,numel(windows));
    for i=1:5
        score = max(data(:,:,ismember([1 4 8],windows{i})),[],3,'omitnan');
        maxima = sort(max(score,[],2,'omitnan'),'descend');
        gates(i) = maxima(3)+(maxima(2)-maxima(3))/2;
        if maxima(2)==maxima(3), gates(i)=maxima(2)+eps(maxima(2)); end
        assert(nnz(maxima>=gates(i))<=2);
    end
    previous = jsondecode(fileread(fullfile(root,'结果','弱光多帧捕获_20261126','calibration','frozen.json')));
    assert(previous.selected_K==4);
    gates(6:7) = [previous.historical_threshold,previous.selected_threshold];
    writetable(dark_table(data,method,windows,symbols,gates,"calibration"), ...
        fullfile(out,'无光门限标定.csv'),'Encoding','UTF-8');
    devSeeds = [638000 716501 716502 726601:726605];
    dev = table;
    for seed=devSeeds
        for dose=["low","medium"]
            [camera,axis_m,t,truth] = dev_input(root,seed,dose);
            for i=1:numel(windows)
                g=uwld_adaptive_capture(camera,axis_m,t,windows{i},gates(i));
                if i>=6
                    old=uwld_multiframe_capture(camera,axis_m,t,windows{i},gates(i));
                    assert(isequal(old.status,g.status) && max(abs(old.commands_m-g.commands_m),[],'all')<1e-12);
                end
                if seed==devSeeds(1)
                    short=uwld_adaptive_capture(camera(:,:,1:25),axis_m,t(1:25),windows{i},gates(i));
                    assert(isequaln(g.commands_m(1:25,:),short.commands_m) && isequaln(g.status(1:25),short.status));
                end
                assert(isequaln(g.commands_m(2:end,:),fillmissing(g.estimates_m(1:end-1,:),'constant',0)));
                bound=5*mean(diff(axis_m));
                good=g.declared & vecnorm(g.measurements_m-truth,2,2)<=bound;
                issued=[false;cummax(good(1:end-1))] & vecnorm(g.commands_m-truth,2,2)<=bound;
                iFound=find(good,1); f1=NaN; t1=NaN; tCommand=NaN; capped=4;
                if ~isempty(iFound), f1=iFound; t1=t(f1); capped=t1; end
                iCommand=find(issued,1);
                if ~isempty(iCommand), tCommand=t(iCommand); end
                drow=table(seed,dose,method(i),symbols(i),gates(i),f1,t1,tCommand, ...
                    any(good & t<=1),any(good),nnz(g.declared & ~good),capped,'VariableNames', ...
                    {'seed','dose','method','windows','threshold','first_correct_frame','first_correct_s', ...
                    'first_correct_command_s','correct_by_1s','correct_by_end','wrong_declarations','failure_capped_s'});
                dev=[dev;drow]; %#ok<AGROW>
            end
        end
    end
    writetable(dev,fullfile(out,'开发序列评分.csv'),'Encoding','UTF-8');
    ranking=zeros(3,6);
    for i=3:5
        m=dev.method==method(i);
        medium=dev(m & dev.dose=="medium",:);
        low=dev(m & dev.dose=="low",:);
        ranking(i-2,:)=[-nnz(medium.first_correct_command_s<=.08+1e-10), ...
            -nnz(low.correct_by_1s),-nnz(low.correct_by_end),sum(low.failure_capped_s),numel(windows{i}),i];
    end
    rankTable=array2table(ranking,'VariableNames',{'negative_medium_fast','negative_low_1s', ...
        'negative_low_end','low_capped_s','branch_count','candidate_index'});
    rankTable.method=method(ranking(:,end)).';
    writetable(rankTable,fullfile(out,'开发候选排序.csv'),'Encoding','UTF-8');
    ranking=sortrows(ranking);
    chosen=ranking(1,end);
    c=struct('selected_windows',windows{chosen},'selected_method',method(chosen), ...
        'adaptive_threshold',gates(chosen),'single_threshold',gates(1),'four_threshold',gates(2), ...
        'historical_single_threshold',gates(6),'historical_four_threshold',gates(7), ...
        'all_methods',method,'all_windows',{windows},'all_thresholds',gates,'window_labels',symbols, ...
        'calibration_seed',calSeed,'validation_seed',testSeed,'dev_seeds',devSeeds, ...
        'substreams',1:200,'blank_poisson_mean_e',12,'blank_read_noise_sd_e',4, ...
        'blank_budget_per_200',2,'fps',25,'frames',100,'source_sha256',digest, ...
        'selection_rule',"maximize medium correct command by .08s; then low correct by 1s, by end, capped delay; fewer branches", ...
        'frozen_utc',string(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss')));
    tmp=manifest+".tmp";
    fid=fopen(tmp,'w','n','UTF-8'); assert(fid>=0);
    fprintf(fid,'%s\n',jsonencode(c,'PrettyPrint',true)); fclose(fid);
    movefile(tmp,manifest);
end
c=jsondecode(fileread(manifest));
for i=1:numel(digest)
    assert(strcmpi(digest(i).sha256,c.source_sha256(i).sha256),'实验源码和已冻结指纹不符。');
end
fprintf("FROZEN %s %.9f, single %.9f four %.9f\n",c.selected_method,c.adaptive_threshold,c.single_threshold,c.four_threshold);
dest=fullfile(out,'独立无光验证.csv');
if ~isfile(dest)
    scores=dark_scores(testSeed);
    result=dark_table(scores,method,windows,symbols,c.all_thresholds,"validation");
    writable=dest+".tmp.csv";
    writetable(result,writable,'Encoding','UTF-8'); movefile(writable,dest);
end
fprintf("DONE adaptive calibration\n");
end

function scores=dark_scores(seed)
% 使用完整序列最大值校准，同时考虑全窗、全部可用时刻和全部预定窗口。
n=108;
x=((1:n)-(n+1)/2)*(.024/144);
edges=[-inf unique(gammainc(12,1:100,'upper'),'stable')];
edges=[edges(edges<1) inf];
scores=nan(200,100,3);
stream=RandStream('mrg32k3a','Seed',seed);
for j=1:200
    stream.Substream=j;
    count=discretize(rand(stream,n,n,100),edges)-1;
    cam=single(count+4*randn(stream,n,n,100));
    e=uwld_adaptive_evidence(cam,x,[1 4 8],false);
    scores(j,:,:)=reshape(e.peaks,1,100,3);
    if mod(j,40)==0, fprintf("Blank %d %d/200\n",seed,j); end
end
end

function T=dark_table(data,method,windows,symbols,gates,split)
parts=cell(numel(windows),1);
for i=1:numel(windows)
    score=max(data(:,:,ismember([1 4 8],windows{i})),[],3,'omitnan');
    [has,first]=max(score>=gates(i),[],2);
    first(~has)=NaN;
    parts{i}=table(repmat(split,200,1),(1:200)',repmat(method(i),200,1), ...
        repmat(symbols(i),200,1),repmat(gates(i),200,1),max(score,[],2,'omitnan'),has,first, ...
        'VariableNames',{'split','substream','method','windows','threshold','segment_max_z', ...
        'any_false_lock','first_false_frame'});
end
T=vertcat(parts{:});
end

function [cam,x,t,truth]=dev_input(root,seed,dose)
assert(ismember(seed,[638000 716501 716502 726601:726605]));
prev=fullfile(root,'结果','弱光跟踪验证_20261125');
if seed>=726601
    p=fullfile(root,'结果','弱光多帧捕获_20261126','blind',"seed"+seed+"_"+dose,'观测与结果.mat');
    a=load(p,'camera_e','camera_axis_m','time_s','truth_xy_m');
    cam=a.camera_e; x=a.camera_axis_m; t=a.time_s; truth=a.truth_xy_m;
elseif seed>=716501
    p=fullfile(prev,"holdout_"+seed+"_offset_"+dose,'相机与跟踪.mat');
    a=load(p,'camera_e','camera_axis_m','obs');
    cam=a.camera_e; x=a.camera_axis_m; t=a.obs.time_s; truth=[a.obs.truth_x_m,a.obs.truth_y_m];
else
    previous=fullfile(root,'结果','UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38');
    runs=uwld_load_results(previous); r=runs{1};
    indices=37:252; ix=indices+24; iy=indices-18;
    x=reshape(r.x_m(ix),1,[]); x=x-mean(x);
    y=reshape(r.x_m(iy),1,[]); y=y-mean(y);
    assert(max(abs(x-y))<1e-12);
    crop=r.waves{1}.ballistic_map_w(iy,ix,:)+r.scattering.map_w(iy,ix);
    t=r.time_s(:);
    cam=zeros(108,108,numel(t),'single'); truth=zeros(numel(t),2);
    cx=(x(1:2:end)+x(2:2:end))/2;
    c=struct('seed',seed,'level',6,'dose',dose,'noise_enabled',true);
    for f=1:numel(t)
        p=crop(:,:,f); mass=sum(p,'all');
        truth(f,:)=[sum(p,1)*x',sum(p,2)'*y']/mass;
        h=p(1:2:end,1:2:end)+p(2:2:end,1:2:end)+p(1:2:end,2:2:end)+p(2:2:end,2:2:end);
        obs=uwld_localize(h,cx,c,f);
        cam(:,:,f)=single(obs.image_e);
    end
    x=cx;
end
end

function digest=sha(path)
md=java.security.MessageDigest.getInstance('SHA-256');
f=fopen(path,'rb'); assert(f>=0); c=onCleanup(@()fclose(f)); %#ok<NASGU>
md.update(fread(f,Inf,'*uint8'));
digest=lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2)',1,[]));
end
