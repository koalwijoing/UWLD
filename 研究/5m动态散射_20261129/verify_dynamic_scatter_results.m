function verify_dynamic_scatter_results(out)
% 从保存的父光子历史复算配对分类变化与位置差，不追迹新光子。
d=load(fullfile(out,'配对父历史与光场.mat'),'p','times','straight','moving','ballisticW','scatterMaps','jointMaps','check');
summary=readtable(fullfile(out,'配对功率汇总.csv'),'TextType','string','Encoding','UTF-8');
S=numel(d.straight);
records=table();
for k=1:numel(d.times)
    for s=1:S
        run=d.moving{k,s};
        baseline=d.straight{s};
        first=d.moving{1,s};
        common=run.score_w(:,1)>0 & baseline.score_w(:,1)>0;
        paired=run.score_w(:,1)>0 & first.score_w(:,1)>0;
        dist=vecnorm(run.position_m-baseline.position_m,2,2);
        distTime=vecnorm(run.position_m-first.position_m,2,2);
        assert(all(isfinite(dist)));
        tab=table(d.p.mc_seed+s-1,d.times(k),nnz(common),sqrt(mean(dist(common).^2))*1e6, ...
            nnz(paired),sqrt(mean(distTime(paired).^2))*1e6, ...
            'VariableNames',{'seed','time_s','shared_window_hits_straight','rms_landing_delta_vs_straight_um', ...
            'shared_window_hits_t0','rms_landing_delta_vs_t0_um'});
        records=[records;tab]; %#ok<AGROW>
        assert(abs(run.absorbed_w+run.forward_w+run.backward_w-d.p.input_w)<1e-14);
    end
    compare=summary(summary.time_s==d.times(k),:);
    assert(height(compare)==3);
    runs=d.moving(k,:);
    score=cellfun(@(r)r.score_w,runs,'UniformOutput',false);
    score=vertcat(score{:});
    assert(isequal(sum(score>0,1).',compare.scatter_hits));
    assert(max(abs(sum(score,1).'/S-compare.scatter_w))<1e-17);
    assert(max(abs(sqrt(size(score,1))*std(score).'/S-compare.mc_se_w))<1e-17);
    assert(abs(sum(d.scatterMaps(:,:,k),'all')-compare.scatter_w(1))<1e-17);
    assert(abs(sum(d.jointMaps(:,:,k),'all')-compare.joint_dynamic_w(1))<1e-17);
end
writetable(records,fullfile(out,'共同入窗父历史落点.csv'),'Encoding','UTF-8');
fprintf('PASS independent saved parent-history check for all nine region means, standard errors and ledgers\n');
disp(records);
end
