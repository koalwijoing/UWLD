function u3_confirm_region(seed)
% Confirm aperture result with fresh parents and unchanged proposal.
root=fileparts(mfilename('fullpath'));
p=u3_setup(root);
p.packets=16384;
w=uwld_wave(p,[],1);
m=ds_medium(p,w.phase_rad,16);
m.grid_half=m.half; m.profile=1;
assert(ismember(seed,[654101,654102,654103]));
path=fullfile(root,'权重与分区',sprintf('region_confirm_%d.mat',seed));
assert(~isfile(path));
c=cputime; t=tic;
r=u3_trace(p,[],seed,16,true,medium=m,method="hybrid",cone_directions=8,terminal_depth_m=p.distance_m,proposal="region");
batch=struct('N',p.packets,'seed',seed,'family',seed,'proposal','region','depth_m',p.distance_m, ...
    'CPU_s',cputime-c,'wall_s',toc(t),'config',p);
assert(abs(r.closure_rel)<1e-10);
tmp=[path,'.partial']; save(tmp,'r','batch','-v7'); movefile(tmp,path);
fprintf('Independent validation seed %d, R3 %.6f uW.\n',seed,sum(r.score_w(:,2))*1e6);
end
