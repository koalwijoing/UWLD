addpath('E:/UWLD/研究/动态散射_R3_估计器验证');
stage6='E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130';
dep='E:/UWLD/研究/动态散射估计器与应用验收_20261129';
series='E:/UWLD/研究/阶段四配对功率矩独立验收_20261130';
addpath(stage6,dep,series);
p=u4_setup(dep); sphere=uwld_scatter_phase(p);
inversePhase=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
outdir='E:/UWLD/研究/动态散射_R3_估计器验证/移交/方向采样'; if ~isfolder(outdir), mkdir(outdir); end
% 配置
fid=fopen(fullfile(outdir,'config.json'),'w'); fwrite(fid,jsonencode(p)); fclose(fid);
% 方向样本：两个距离，各 2000 批×8 槽
rng(20261130); N=2000; K=8; depths=[0.010,0.600];
fid=fopen(fullfile(outdir,'direction_samples.csv'),'w');
fprintf(fid,'depth_m,batch,slot,inc_x,inc_y,inc_z,v_x,v_y,v_z,pdf_sr,qmix_sr,weight_p_over_q\n');
for d=depths
    pos=repmat([0,0,p.distance_m-d],N,1);
    inc=randn(N,3); inc=inc./sqrt(sum(inc.^2,2));
    random=rand(N,K,3);
    [v,pdf,qmix]=r3_multiple(sphere,inversePhase,pos,inc,random,p);
    wt=pdf./qmix;
    for b=1:N
        for k=1:K
            row=(b-1)*K+k;
            fprintf(fid,'%.6f,%d,%d,%.10e,%.10e,%.10e,%.10e,%.10e,%.10e,%.10e,%.10e,%.10e\n',d,b,k,inc(b,1),inc(b,2),inc(b,3),v(row,1),v(row,2),v(row,3),pdf(row),qmix(row),wt(row));
        end
    end
    fprintf('depth %.3f done mean weight %.6f\n',d,mean(wt));
end
fclose(fid);
% 方环支撑样本
fid=fopen(fullfile(outdir,'ring_support_samples.csv'),'w');
fprintf(fid,'region,ux,uy,proj_x_mm,proj_y_mm,in_ring\n');
for region=[2 3]
    M=20000; uu=rand(M,3); pos=repmat([0,0,p.distance_m-0.1],M,1);
    v=r3_area_dir(pos,uu,p.distance_m,region);
    dd=p.distance_m-pos(:,3); proj=pos(:,1:2)+dd.*v(:,1:2)./v(:,3);
    mm=max(abs(proj),[],2);
    if region==2, ok=mm>0.003 & mm<=0.008; else, ok=mm>0.008 & mm<=0.012; end
    for i=1:M
        fprintf(fid,'%d,%.10e,%.10e,%.8f,%.8f,%d\n',region,uu(i,1),uu(i,2),1000*proj(i,1),1000*proj(i,2),ok(i));
    end
    fprintf('region %d in_ring %.6f mean_x_mm %.6f\n',region,mean(ok),1000*mean(proj(:,1)));
end
fclose(fid);
disp('EXPORT_DONE');
