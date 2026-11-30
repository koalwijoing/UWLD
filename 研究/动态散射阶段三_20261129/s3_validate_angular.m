function s3_validate_angular()
root=fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(root)),fullfile(fileparts(root),'动态散射阶段一二_20261129'));
p=uwld_defaults();
p.grid=96;
sphere=uwld_scatter_phase(p);
inv=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
rng=RandStream('mrg32k3a','Seed',652201);
radii=[p.main_radius_m,p.comparison_radius_m];
x=sphere.cdf_mu;
pdf=diff(sphere.unique_cdf)./(2*pi*diff(x));
stats=table();
for exitDistance=[.008,.08,.15]
    N=3072;
    pos=repmat([0 0 p.distance_m-exitDistance],N,1);
    direction=repmat([0 0 1],N,1);
    raw=rand(rng,N,32,3);
    index=0:31;
    raw(:,:,2)=(raw(:,:,2)+mod(index,4))/4;
    raw(:,:,3)=(raw(:,:,3)+floor(index/4))/8;
    [q,map,expo]=s3_conditional(p,[],sphere,inv,pos,direction,ones(N,1),raw,radii,zeros(N,1),[.008,.012,.024,.048]);
    assert(abs(sum(q(:,1))-sum(map,'all'))<1e-11 && all(expo<=[sum(q,1)].'+1e-11,'all'));
    for i=1:2
        cutoff=max(cosd(p.fov_deg),exitDistance/hypot(exitDistance,radii(i)));
        left=max(x(1:end-1),cutoff);
        width=x(2:end)-left;
        ok=width>0;
        d=width(ok);
        mid=left(ok)+d/2;
        mu=[mid-d/sqrt(12),mid+d/sqrt(12)];
        exact=2*pi*sum(d.*pdf(ok).*mean(exp(-(p.absorption+p.scattering)*exitDistance./mu),2));
        val=mean(q(:,i+1));
        se=std(q(:,i+1))/sqrt(N);
        stats=[stats;table(exitDistance,radii(i),exact,val,se,(val-exact)/se, ...
            'VariableNames',{'distance_m','radius_m','analytic','estimate','se','z'})]; %#ok<AGROW>
    end
end
writetable(stats,fullfile(root,'光晕专项','均匀介质方向分层验证.csv'),'Encoding','UTF-8');
assert(all(abs(stats.z)<4));
fprintf('PASS product-angle validation, largest deviation %.3f SE.\n',max(abs(stats.z)));
end
