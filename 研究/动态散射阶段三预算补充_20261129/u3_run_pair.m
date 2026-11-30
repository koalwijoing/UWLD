function u3_run_pair()
root=fileparts(mfilename('fullpath'));
p=u3_setup(root);
p.packets=16384;
w=uwld_wave(p,[],1);
[outer,meta]=s3_outer(p,w.phase_rad,651101,0);
m=ds_medium(p,w.phase_rad,16);
m.grid_half=m.half; m.profile=1;
mother=m;
mother.projected=outer; mother.grid_half=meta.width_m/2; mother.dx=meta.dx_m; mother.n=meta.grid;
labels=["native24","joined24","joined48","joined96","beta44_48","beta43_48"];
support=[.012,.012,.024,.048,.024,.024];
profiles=[1,1,1,1,2,3];
for i=1:6
    medium=mother;
    if i==1, medium=m; end
    medium.half=support(i); medium.core=support(i)-.004; medium.profile=profiles(i);
    test=p; test.packets=512;
    a=u3_trace(test,[],654001,16,true,medium=medium,method="hybrid",backend="matlab",detail=false);
    b=u3_trace(test,[],654001,16,true,medium=medium,method="hybrid",backend="mex",detail=false);
    err=max(vecnorm(a.position_m-b.position_m,2,2));
    assert(err<1e-9 && isequal(a.status,b.status) && isequal(a.order,b.order));
    fprintf('Pair medium %s: MEX path regression %.3g m.\n',labels(i),err);
    for family=653301:653303
        for block=1:2
            seed=family*1000+block;
            filename=fullfile(root,'代理场配对',sprintf('%s_%d_block%03d.mat',labels(i),family,block));
            if isfile(filename), continue; end
            c=cputime; t=tic;
            r=u3_trace(p,[],seed,16,true,medium=medium,method="hybrid",cone_directions=8,terminal_depth_m=.15);
            batch=struct('case_name',labels(i),'family',family,'seed',seed,'block',block,'N',p.packets, ...
                'config',p,'support_m',support(i),'profile',profiles(i),'extension_seed',meta.outer_seed, ...
                'max_core_change_m',meta.native_core_projected_error_m,'CPU_s',cputime-c,'wall_s',toc(t));
            temp=[filename,'.partial']; save(temp,'r','batch','-v7'); movefile(temp,filename);
            fprintf('%s, family %d block %d, %.2f s.\n',labels(i),family,block,batch.wall_s);
        end
    end
end
end
