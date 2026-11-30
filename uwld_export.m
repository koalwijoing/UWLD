function output = uwld_export(runs,parent)
% Store each run in an independent folder after all files are written.
if ~iscell(runs), runs = {runs}; end
parent = char(parent);
stamp = char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'));
[~,unique_name] = fileparts(tempname(parent));
output = fullfile(parent,['UWLD_' stamp '_' unique_name]);
temporary = [output '.partial'];
[ok,msg] = mkdir(temporary);
assert(ok,'%s',msg);
save(fullfile(temporary,'仿真结果.mat'),'runs','-v7.3');
summary = cell(1,numel(runs));
for k = 1:numel(runs)
    r = runs{k};
    name = sprintf('子谐波%d级',r.parameters.subharmonic_levels);
    rows = cellfun(@(w) w.metrics,r.waves,'UniformOutput',false);
    writetable(vertcat(rows{:}),fullfile(temporary,[name '_逐帧数据.csv']),'Encoding','UTF-8');
    s = r.scattering;
    if isfield(s,'ledger') && ~isempty(s.ledger)
        writetable(struct2table(s.ledger),fullfile(temporary,[name '_蒙特卡洛账本.csv']), ...
            'Encoding','UTF-8');
    end
    summary{k} = struct('matlab_release',version('-release'),'aperture_radii_m',r.aperture_radii_m, ...
        'parameters',r.parameters,'series',{r.series}, ...
        'scatter_l2_se_native',s.relative_l2_se,'scatter_l2_se_half',s.relative_half_l2_se, ...
        'wave_spectrum_parameters',r.active_spectrum_parameters);
    if isfield(r,'imported_python'), summary{k}.imported_python = r.imported_python; end
    if isfield(r,'source_version'), summary{k}.source_version = r.source_version; end
end
[f,reason] = fopen(fullfile(temporary,'结果概要.json'),'w','n','UTF-8');
assert(f>=0,'%s',reason);
closer = onCleanup(@() fclose(f));
fprintf(f,'%s\n',jsonencode(summary,'PrettyPrint',true));
clear closer
[ok,msg] = movefile(temporary,output);
assert(ok,'%s',msg);
end

