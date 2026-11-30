function u3_run_region()
root=fileparts(mfilename('fullpath'));
p=u3_setup(root);
u3_validate_region(root,p);
w=uwld_wave(p,[],1);
m=ds_medium(p,w.phase_rad,16);
m.grid_half=m.half; m.profile=1;
p.packets=16384;
for family=653101:653103
    for job=1:2
        seed=family*1000+job;
        for design=["region60","region_all"]
            if design=="region60", depth=.6; else, depth=p.distance_m; end
            path=fullfile(root,'权重与分区',sprintf('%s_%d_block%03d.mat',design,family,job));
            if isfile(path), continue; end
            ct=cputime; wt=tic;
            r=u3_trace(p,[],seed,16,true,medium=m,method="hybrid",cone_directions=8,terminal_depth_m=depth,proposal="region");
            batch=struct('N',p.packets,'seed',seed,'family',family,'design',design,'depth_m',depth, ...
                'CPU_s',cputime-ct,'wall_s',toc(wt),'config',p);
            assert(abs(r.closure_rel)<1e-10);
            tmp=[path,'.partial']; save(tmp,'r','batch','-v7'); movefile(tmp,path);
            fprintf('%s family %d block %d, %.2f s.\n',design,family,job,batch.wall_s);
        end
    end
end
end

function u3_validate_region(root,p)
sphere=uwld_scatter_phase(p);
native=diff(sphere.unique_cdf)./(2*pi*diff(sphere.cdf_mu));
inv=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
rng=RandStream('mrg32k3a','Seed',653299);
N=8192;
K=16;
rows=table();
for d=[.03,.15,.6]
    pos=repmat([0,0,p.distance_m-d],N,1);
    direction=repmat([0,0,1],N,1);
    [score,map]=u3_conditional(p,[],sphere,inv,pos,direction,ones(N,1),rand(rng,N,K,3), ...
        [p.main_radius_m p.comparison_radius_m],zeros(N,1),[.008,.012,.024,.048],"region",false);
    assert(abs(sum(score(:,1))-sum(map,'all'))<1e-10);
    fine=independent_plane_integral(1152,d,p,sphere,native);
    coarse=independent_plane_integral(576,d,p,sphere,native);
    mean_score=mean(score(:,4:6),1);
    se=std(score(:,4:6),0,1)/sqrt(N);
    assert(max(abs((fine-coarse)./fine))<.005,'独立面元积分未达到精度。');
    z=(mean_score-fine)./se;
    assert(all(abs(z)<4),'分区条件估计与独立面元积分不相容。');
    rows=[rows;table(repmat(d,3,1),(1:3).',fine.',mean_score.',se.',z.', ...
        'VariableNames',{'axial_m','region','reference','estimate','se','z'})]; %#ok<AGROW>
end
writetable(rows,fullfile(root,'权重与分区','均匀介质分区独立积分.csv'),'Encoding','UTF-8');
fprintf('Validated planar proposal; largest %.3f standard errors.\n',max(abs(rows.z)));
end

function out=independent_plane_integral(N,d,p,sphere,pdf)
dx=p.window_m/N;
x=((0:N-1)-N/2+.5)*dx;
[X,Y]=meshgrid(x);
r=sqrt(d^2+X.^2+Y.^2);
mu=d./r;
j=discretize(mu,[-Inf;sphere.cdf_mu(2:end-1);Inf]);
weight=pdf(j).*exp(-(p.absorption+p.scattering)*r).*d./r.^3*dx^2;
weight(mu<cosd(p.fov_deg))=0;
b=max(abs(X),abs(Y));
out=[sum(weight(b<=.003)),sum(weight(b>.003 & b<=.008)),sum(weight(b>.008))];
end
