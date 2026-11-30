function u3_run_budget(family,maxBudget)
root=fileparts(mfilename('fullpath'));
p=u3_setup(root);
out=fullfile(root,'原始分批');
plan=jsondecode(fileread(fullfile(root,'预算协议.json')));
targets=plan.packets_per_family;
assert(ismember(maxBudget,targets));
assert(ismember(family,plan.seed_families));
assert(isfile(fullfile(root,'加速验证.json')),'先完成 MEX 对照验收。');
validation=jsondecode(fileread(fullfile(root,'加速验证.json')));
assert(validation.passed);
w=uwld_wave(p,[],1);
m=ds_medium(p,w.phase_rad,16);
m.grid_half=m.half; m.profile=1;
job=0;
done=0;
for target=targets(:).'
    if target>maxBudget, break; end
    while done<target
        N=min(plan.chunk_size,target-done);
        job=job+1;
        seed=family*1000+job;
        path=fullfile(out,sprintf('family%d_block%03d.mat',family,job));
        if isfile(path)
            chk=load(path,'batch');
            b=chk.batch;
            assert(b.N==N && b.seed==seed && b.start==done && strcmp(b.proposal,'legacy'), ...
                '断点文件与预算协议不符。');
        else
            p.packets=N;
            ct=cputime; wt=tic;
            result=u3_trace(p,[],seed,16,true,medium=m,method="hybrid",cone_directions=8,terminal_depth_m=.60);
            batch=struct('N',N,'seed',seed,'family',family,'start',done,'end',done+N,'budget_level',target, ...
                'CPU_s',cputime-ct,'wall_s',toc(wt),'K',8,'depth_m',.60,'proposal','legacy','config',p);
            assert(abs(result.closure_rel)<1e-10);
            assert(max(abs(sum(result.score_w(:,4:6),2)-result.score_w(:,1)))<1e-15*p.input_w);
            temp=[path,'.partial'];
            save(temp,'result','batch','-v7');
            [ok,msg]=movefile(temp,path);
            assert(ok,msg);
        end
        done=done+N;
        fprintf('family %d %d/%d parents; block %d %.2f wall s\n',family,done,maxBudget,job,batch_wall(path));
    end
    fprintf('CHECKPOINT family %d %d parents\n',family,target);
end
end

function time=batch_wall(file)
a=load(file,'batch');
time=a.batch.wall_s;
end
