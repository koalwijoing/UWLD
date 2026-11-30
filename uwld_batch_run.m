function summary = uwld_batch_run(base,scenarios,folder,progress)
% 配置逐个合并到 base。每个工况仅在完整导出后进入汇总，重跑可恢复。
arguments
    base (1,1) struct
    scenarios struct
    folder (1,1) string
    progress (1,1) function_handle = @(~,~) []
end
assert(~isempty(scenarios),'批量配置中没有工况。');
if ~isfolder(folder), mkdir(folder); end
receipt = fullfile(folder,'批处理协议.mat');
protocol = struct('base',base,'scenarios',scenarios,'source_version',uwld_version_stamp());
if isfile(receipt)
    old = load(receipt,'protocol');
    assert(isfield(old,'protocol') && isequaln(old.protocol,protocol), ...
        'UWLD:BatchProtocol','该目录已有不同模型或参数的批次，请选新目录。');
else
    temporary = tempname(folder)+".mat";
    save(temporary,'protocol');
    [ok,msg] = movefile(temporary,receipt);
    assert(ok,'%s',msg);
end
rows = {};
count = numel(scenarios);
elapsed = tic;
for index = 1:count
    work = fullfile(folder,sprintf('工况%04d',index));
    if ~isfolder(work), mkdir(work); end
    found = dir(fullfile(work,'UWLD_*'));
    found = found([found.isdir] & ~endsWith({found.name},'.partial'));
    if isempty(found)
        p = base;
        keys = fieldnames(scenarios(index));
        for j = 1:numel(keys)
            name = keys{j};
            assert(isfield(p,name),'未知批处理参数 %s。',name);
            if ~isempty(scenarios(index).(name)), p.(name) = scenarios(index).(name); end
        end
        run = uwld_run(p,@report);
        dest = uwld_export(run,work);
    else
        assert(numel(found)==1,'工况 %d 存在多个完整结果。',index);
        dest = fullfile(work,found.name);
        restored = uwld_load_results(dest);
        run = restored{1};
    end
    for radius = 1:numel(run.aperture_radii_m)
        data = cellfun(@(s) s.mean_w(radius),run.series);
        [mean_w,half_w] = t_interval(data);
        rows(end+1,:) = {index,run.parameters.distance_m,run.parameters.absorption, ...
            run.parameters.scattering,run.parameters.chi_t,run.aperture_radii_m(radius), ...
            numel(data),mean_w,half_w,string(dest)}; %#ok<AGROW>
    end
    summary = cell2table(rows,'VariableNames',{'case_id','distance_m','absorption_m_inv', ...
        'scattering_m_inv','chi_t','radius_m','wave_seed_count','mean_power_w','ci95_half_w','case_folder'});
    temporary = tempname(folder)+".csv";
    writetable(summary,temporary,'Encoding','UTF-8');
    [ok,msg] = movefile(temporary,fullfile(folder,'批量仿真汇总.csv'),'f');
    assert(ok,'%s',msg);
    report(1,'工况已归档');
end

    function report(fraction,message)
        done = index-1+fraction;
        remaining = toc(elapsed)*(count-done)/max(done,eps);
        if done==0, remaining = NaN; end
        progress(done/count,sprintf('%d/%d · 预计剩余 %.0f s · %s',index,count,remaining,message));
    end
end

function [center,half] = t_interval(values)
center = mean(values);
n = numel(values);
half = NaN;
if n>1
    df = n-1;
    z = betaincinv(.05,df/2,.5);
    half = sqrt(df*(1/z-1))*std(values,0)/sqrt(n);
end
end
