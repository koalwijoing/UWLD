function u4_medium()
root=fileparts(mfilename('fullpath'));
p=u4_setup(root);
p.wave_seed=638002;
p.packets=16384;
w=uwld_wave(p,[],1);
[outer,meta]=s3_outer(p,w.phase_rad,655801,0);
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
    for family=655701:655703
        filename=fullfile(root,'代理场',sprintf('%s_%d.mat',labels(i),family));
        if isfile(filename), continue; end
        c=cputime; t=tic;
        r=u3_trace(p,[],family,16,true,medium=medium,method="hybrid",cone_directions=8,terminal_depth_m=.15,detail=false);
        batch=struct('case_name',labels(i),'seed',family,'N',p.packets,'config',p, ...
            'support_m',support(i),'profile',profiles(i),'extension_seed',meta.outer_seed, ...
            'max_core_change_m',meta.native_core_projected_error_m,'CPU_s',cputime-c,'wall_s',toc(t));
        assert(abs(r.closure_rel)<1e-10);
        tmp=[filename,'.partial']; save(tmp,'r','batch','-v7'); movefile(tmp,filename);
        fprintf('%s family %d, %.2f s\n',labels(i),family,batch.wall_s);
    end
end
end
