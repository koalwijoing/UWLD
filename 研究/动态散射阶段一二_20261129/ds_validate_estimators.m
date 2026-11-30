function v=ds_validate_estimators(p)
% 独立均匀介质积分与自由程目标分布检查。
stream=RandStream('mrg32k3a','Seed',650121);
N=120000;
[s,w,~,Q,P,cuts]=ds_first_flight(rand(stream,N,1),p.scattering,p.distance_m);
assert(abs(sum(P)-1)<4*eps && all(P>0) && abs(sum(Q)-1)<4*eps);
survival=s>=p.distance_m;
zMass=zscore_known(w,1);
zSurvive=zscore_known(w.*survival,exp(-p.scattering*p.distance_m));
zMoment=zscore_known(w.*exp(-p.scattering*s),.5);
assert(all(abs([zMass,zSurvive,zMoment])<4));
sphere=uwld_scatter_phase(p);
inverse=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
phaseEdges=sphere.cdf_mu;
phasePDF=diff(sphere.unique_cdf)./(2*pi*diff(phaseEdges));
support=[p.main_radius_m,p.comparison_radius_m];
points=[.008,.08,.15];
checks=table();
for i=1:numel(points)
    d=points(i);
    M=3072;
    K=16;
    start=repmat([0 0 p.distance_m-d],M,1);
    incident=repmat([0 0 1],M,1);
    [estimate,map]=ds_conditional(p,[],sphere,inverse,start,incident,ones(M,1),rand(stream,M,K,3),support);
    assert(abs(sum(estimate(:,1))-sum(map,'all'))<1e-10);
    for j=1:2
        cutoff=max(cosd(p.fov_deg),d/hypot(d,support(j)));
        low=max(phaseEdges(1:end-1),cutoff);
        high=phaseEdges(2:end);
        keep=high>low;
        mid=(high(keep)+low(keep))/2;
        width=high(keep)-low(keep);
        x=[mid-width/sqrt(12),mid+width/sqrt(12)];
        truth=2*pi*sum(width.*phasePDF(keep).*mean(exp(-(p.absorption+p.scattering)*d./x),2));
        score=estimate(:,j+1);
        z=zscore_known(score,truth);
        checks=[checks;table(d,support(j),truth,mean(score),std(score)/sqrt(M),z, ...
            'VariableNames',{'last_axial_distance_m','radius_m','analytic','sample_mean','sample_se','z'})]; %#ok<AGROW>
    end
end
assert(all(abs(checks.z)<4),'均匀介质的条件积分验证失败。');
v=struct('stratum_target_mass',P,'stratum_proposal_mass',Q,'stratum_edges_m',cuts, ...
    'launch_importance_z',zMass,'unscattered_exit_z',zSurvive,'laplace_first_flight_z',zMoment, ...
    'axisymmetric_checks',checks);
fprintf('PASS fixed homogeneous benchmarks, worst z=%.3f\n',max(abs(checks.z)));
end

function z=zscore_known(x,exact)
z=(mean(x)-exact)/(std(x)/sqrt(numel(x)));
end
