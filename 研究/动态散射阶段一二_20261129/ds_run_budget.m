function ds_run_budget(which,seedNumber)
% Each job has its own raw output files and uses an explicitly frozen seed.
folder=fileparts(mfilename('fullpath'));
out=fullfile(folder,'阶段二');
addpath(fileparts(fileparts(folder)));
stage1=jsondecode(fileread(fullfile(folder,'阶段一','验证.json')));
assert(stage1.pass,'统计试验需先通过阶段一网格步长诊断。');
p=uwld_defaults();
p.grid=288; p.layers=160; p.frames=2; p.fps=1.25; p.wave_seed=638000; p.nee=false;
p.mc_count=1;
p.wave_count=1;
w=uwld_wave(p,[],[1 2]);
steps=16;
K=8;
if strcmp(which,'reference')
    method="analog";
    seed=650200+seedNumber;
    for n=[8192,32768,98304]
        run_one(method,seed,n,1);
    end
elseif strcmp(which,'variance')
    seed=650300+seedNumber;
    run_one("stratified",seed,16384,1);
    run_one("hybrid",seed,16384,1);
    confirmationSeed=650400+seedNumber;
    run_one("hybrid",confirmationSeed,32768,1);
    run_one("hybrid",confirmationSeed,32768,2);
    run_one("hybrid",confirmationSeed,32768,0);
else
    error('未知计算任务。');
end

    function run_one(method,seed,n,frame)
        cfg=p;
        cfg.packets=n;
        if frame==0
            phase=[];
            time=0;
        else
            phase=w.phase_rad(:,:,:,frame);
            time=w.phase_time_s(frame);
        end
        time0=tic;
        cpu0=cputime;
        result=ds_trace(cfg,phase,seed,steps,true,time_s=time,method=method,cone_directions=K);
        cpuSec=cputime-cpu0;
        wallSec=toc(time0);
        assert(abs(result.closure_rel)<=1e-10);
        file=fullfile(out,sprintf('%s_%d_N%d_f%d.mat',method,seed,n,frame));
        assert(~isfile(file),'原始结果不可覆盖。');
        save(file,'result','cfg','frame','time','cpuSec','wallSec','method','seed','steps','K','-v7');
        fprintf('%s %d N=%d f=%d: %.4g/%.4g/%.4g uW, %.2f CPU s\n',method,seed,n,frame, ...
            1e6*sum(result.score_w,1),cpuSec);
    end
end
