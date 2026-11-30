function s3_halo_depth()
folder=fileparts(mfilename('fullpath'));
out=fullfile(folder,'光晕专项');
addpath(fileparts(fileparts(folder)),fullfile(fileparts(folder),'动态散射阶段一二_20261129'));
p=uwld_defaults();
p.grid=288;
p.frames=1;
p.nee=false;
p.wave_seed=638000;
p.packets=8192;
w=uwld_wave(p,[],1);
rows=table();
depths=[.15,.60];
for j=1:2
    maps=zeros(p.grid,p.grid,3);
    conditional=maps;
    totals=zeros(3,3);
    cpu=0;
    for i=1:3
        seed=652100+i;
        c=cputime;
        r=s3_trace(p,w.phase_rad,seed,16,true,method="hybrid",terminal_depth_m=depths(j));
        cpu=cpu+cputime-c;
        original=load(fullfile(out,sprintf('iid8_%d.mat',seed)),'r');
        ref=original.r;
        assert(isequal(r.position_m,ref.position_m) && isequal(r.order,ref.order));
        if j==1
            assert(isequal(r.map_w,ref.map_w) && isequal(r.score_w,ref.score_w));
        end
        maps(:,:,i)=r.map_w;
        conditional(:,:,i)=r.conditional_map_w;
        totals(i,:)=sum(r.score_w,1);
        path=fullfile(out,sprintf('depth%d_%d.mat',round(100*depths(j)),seed));
        assert(~isfile(path));
        save(path,'r','p','seed','depths','j','-v7');
        fprintf('Terminal depth %.2f seed %d: %.3g uW.\n',depths(j),seed,totals(i,1)*1e6);
    end
    a=maps-conditional;
    assert(min(a,[],'all')>=-1e-16);
    dx=p.window_m/p.grid;
    [X,Y]=meshgrid(((0:p.grid-1)-p.grid/2+.5)*dx);
    region=abs(X)<=.003 & abs(Y)<=.003;
    meanMap=mean(maps,3);
    seMap=std(maps,0,3)/sqrt(3);
    varianceTotal=sum(seMap.^2,'all');
    legacyVar=sum(std(a,0,3).^2,'all')/3;
    conditionVar=sum(std(conditional,0,3).^2,'all')/3;
    percent=100*norm(seMap,'fro')/norm(meanMap,'fro');
    rows=[rows;table(depths(j),percent,100*norm(seMap(region))/norm(meanMap(region)), ...
        100*norm(seMap(~region))/norm(meanMap(~region)),cpu,100*legacyVar/varianceTotal, ...
        100*conditionVar/varianceTotal,100*sum(conditional,'all')/sum(maps,'all'),mean(totals(:,1)), ...
        'VariableNames',{'terminal_depth_m','whole_map_l2_rse_pct','core_l2_rse_pct','outside_core_l2_rse_pct', ...
        'cpu_s','analog_variance_pct_of_total','conditional_variance_pct_of_total', ...
        'conditional_power_share_pct','window_w'})]; %#ok<AGROW>
end
writetable(rows,fullfile(out,'末端条件估计范围与图像方差.csv'),'Encoding','UTF-8');
disp(rows);
end
