function s3_weight_audit()
folder=fileparts(mfilename('fullpath'));
out=fullfile(folder,'剖面与覆盖');
runs=dir(fullfile(out,'wave*.mat'));
assert(numel(runs)==48);
rows=table();
for i=1:numel(runs)
    a=load(fullfile(runs(i).folder,runs(i).name),'trace');
    t=a.trace;
    r=t.rows;
    book=(r.absorbed_w+r.forward_w+r.backward_w)/r.realized_input_w-1;
    assert(abs(book)<1e-10 && abs(sum(r.map_w,'all')-sum(r.score_w(:,1)))<1e-17);
    assert(all(r.path_excursion_scattered_w<=sum(r.score_w,1).'+1e-17,'all'));
    assert(all(diff(r.path_excursion_scattered_w,1,2)<=1e-17,'all'));
    x=r.score_w(:,2);
    nonzero=nnz(x>0);
    mass=sum(x);
    ess=mass^2/sum(x.^2);
    rows=[rows;table(t.config.wave_seed,t.time_s,t.case_name,t.mc_seed, ...
        mass,nonzero,ess,max(x)/mass,book, ...
        'VariableNames',{'wave_seed','time_s','case_name','mc_seed','r3_scatter_w','nonzero_parents_r3', ...
        'ess_r3','max_parent_share_r3','energy_error_rel'})]; %#ok<AGROW>
end
writetable(rows,fullfile(out,'3mm父历史权重独立复核.csv'),'Encoding','UTF-8');
fprintf('PASS 48 raw traces, energy / map / weighted exposure, maximum closure %.3g.\n',max(abs(rows.energy_error_rel)));
end
