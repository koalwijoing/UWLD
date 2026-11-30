addpath('E:/UWLD/研究/动态散射_R3_估计器验证');
stage6='E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130';
dep='E:/UWLD/研究/动态散射估计器与应用验收_20261129';
series='E:/UWLD/研究/阶段四配对功率矩独立验收_20261130';
addpath(stage6,dep,series);
p=u4_setup(dep); sphere=uwld_scatter_phase(p);
inversePhase=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
m=120000; K=8; rng(20261130);
depths=[0.001,0.002,0.010,0.100,0.600];
rows=zeros(numel(depths),4);
for ii=1:numel(depths)
    pos=repmat([0,0,p.distance_m-depths(ii)],m,1);
    inc=randn(m,3); inc=inc./sqrt(sum(inc.^2,2));
    random=rand(m,K,3);
    [v,pdf,proposal]=r3_multiple(sphere,inversePhase,pos,inc,random,p);
    ratio=pdf./proposal; rows(ii,:)=[depths(ii),mean(ratio),std(ratio)/sqrt(numel(ratio)),min(proposal)];
    fprintf('depth %.3f m E[p/q]=%.6f se=%.6f minq=%.3e\n',depths(ii),rows(ii,2),rows(ii,3),rows(ii,4));
end
% 方环支撑检查（实际函数）
for region=[2 3]
    uu=rand(80000,3); pos=repmat([0,0,p.distance_m-0.1],80000,1);
    v=r3_area_dir(pos,uu,p.distance_m,region);
    d=p.distance_m-pos(:,3); proj=pos(:,1:2)+d.*v(:,1:2)./v(:,3); mm=max(abs(proj),[],2);
    if region==2, ok=mm>0.003 & mm<=0.008; else, ok=mm>0.008 & mm<=0.012; end
    fprintf('region %d in_ring=%.6f mean_x=%.6f mm\n',region,mean(ok),1000*mean(proj(:,1)));
end
csvwrite(fullfile('E:/UWLD/研究/动态散射_R3_估计器验证','sampler_check.csv'),rows);
