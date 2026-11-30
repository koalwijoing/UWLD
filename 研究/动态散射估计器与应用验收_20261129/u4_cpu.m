function u4_cpu(task,id)
root=fileparts(mfilename('fullpath'));
p=u4_setup(root);
w=uwld_wave(p,[],1);
out=fullfile(root,'等CPU');
if task=="scout"
    p.packets=8192;
    methods=0:2;
    sampleSets=1:2;
    for set=sampleSets
        for method=methods
            seed=655500+set;
            data=run(p,w.phase_rad,seed,method);
            file=fullfile(out,sprintf('scout_%d_%d.mat',method,set));
            save(file,'data','-v7');
        end
    end
elseif task=="confirm"
    protocol=jsondecode(fileread(fullfile(out,'确认协议.json')));
    for method=[0,protocol.selected]
        if method==0, p.packets=protocol.N_baseline; else, p.packets=protocol.N_candidate; end
        data=run(p,w.phase_rad,id,method);
        file=fullfile(out,sprintf('confirm_%d_%d.mat',method,id));
        assert(~isfile(file));
        save(file,'data','-v7');
    end
else
    error('Unknown task.');
end
end

function data=run(p,phase,seed,method)
c=cputime; t=tic;
if method==0
    r=u3_trace(p,phase,seed,16,true,method="hybrid",terminal_depth_m=.6);
else
    r=u4_trace(p,phase,seed,16,true,method="hybrid",terminal_depth_m=.6,selective=method);
end
data=struct('r',r,'seed',seed,'method',method,'p',p,'CPU_s',cputime-c,'wall_s',toc(t));
assert(abs(r.closure_rel)<1e-10);
fprintf('Selective method %d seed %d N=%d CPU %.3f s\n',method,seed,p.packets,data.CPU_s);
end
