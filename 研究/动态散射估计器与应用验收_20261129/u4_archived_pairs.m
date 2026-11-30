function u4_archived_pairs(family)
root=fileparts(mfilename('fullpath'));
u4_setup(root);
old=fullfile(fileparts(root),'动态散射阶段三预算补充_20261129','原始分批');
files=dir(fullfile(old,sprintf('family%d_block*.mat',family)));
assert(numel(files)==48,'预算归档需要48个块。');
out=fullfile(root,'正式配对');
count=0;
for k=1:numel(files)
    parent=load(fullfile(files(k).folder,files(k).name),'batch');
    b=parent.batch;
    assert(b.seed==family*1000+k && b.start==count && strcmp(b.proposal,'legacy') && b.depth_m==.6 && b.K==8);
    count=count+b.N;
    output=fullfile(out,files(k).name);
    if isfile(output), continue; end
    p=b.config;
    c=cputime; t=tic;
    r=u3_trace(p,[],b.seed,16,true,method="hybrid",terminal_depth_m=b.depth_m,cone_directions=b.K,detail=false);
    r=rmfield(r,'strongest_conditional');
    assert(abs(r.closure_rel)<1e-10);
    assert(abs(sum(r.map_w,'all')-sum(r.score_w(:,1)))<1e-16);
    batch=b;
    batch.static_cpu_s=cputime-c;
    batch.static_wall_s=toc(t);
    temp=[output,'.partial']; save(temp,'r','batch','-v7'); movefile(temp,output);
    if ismember(count,[32768,128000,256000,768000])
        fprintf('MATCHED %d %d parents\n',family,count);
    end
end
assert(count==768000);
end
