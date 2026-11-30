function audit_crop_bound()
% 结果/ 下 10 m 弱光研究（只估上界，不重算其指标）：按各研究的相机窗口计算 Δ = c_joint − c_ballistic。
% 窗口与生产代码一致：axis 视图为整幅 288²（uwld_run_weak_tracking 的 axis）；
% offset 视图为 idx=37:252、x 列 +24、y 行 −18 的 216² 偏轴裁剪（receiver_crop、uwld_prepare_capture、
% uwld_prepare_adaptive_capture、uwld_prepare_confirmed_capture、uwld_capture_benchmark 相同）。
% Δ 只取质心之差，与坐标原点无关。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
project = fileparts(research);
res = fullfile(project,'结果');
items = {'弱光研究共用开发种子', fullfile(res,'UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38')};
studies = {'弱光跟踪验证_20261125','弱光多帧捕获_20261126','弱光捕获一致性_20261126','弱光自适应捕获_20261126'};
for s = 1:numel(studies)
    d = dir(fullfile(res,studies{s},'inputs','seed*'));
    for k = 1:numel(d)
        f = fullfile(d(k).folder,d(k).name);
        if isfile(fullfile(f,'仿真结果.mat')), items(end+1,:) = {studies{s}, f}; end %#ok<AGROW>
    end
end
idx = 37:252; xIndex = idx+24; yIndex = idx-18;
rows = {};
for i = 1:size(items,1)
    A = load(fullfile(items{i,2},'仿真结果.mat'),'runs');
    if iscell(A.runs), r = A.runs{1}; else, r = A.runs; end
    clear A
    x = r.x_m(:).';
    sc = r.scattering.map_w;
    for k = 1:numel(r.waves)
        B = r.waves{k}.ballistic_map_w;
        for view = ["axis","offset"]
            if view=="axis"
                Bv = B; Sv = sc; xv = x; yv = x;
            else
                Bv = B(yIndex,xIndex,:); Sv = sc(yIndex,xIndex); xv = x(xIndex); yv = x(yIndex);
            end
            nt = size(Bv,3);
            dd = NaN(nt,2);
            pb = squeeze(sum(Bv,[1 2]));
            for f = 1:nt
                b = Bv(:,:,f);
                j = b+Sv;
                cb = [sum(b,1)*xv.',sum(b,2).'*yv.']/sum(b,'all');
                cj = [sum(j,1)*xv.',sum(j,2).'*yv.']/sum(j,'all');
                dd(f,:) = cj-cb;
            end
            dn = vecnorm(dd,2,2);
            rows{end+1} = table(string(items{i,1}),r.wave_seeds(k),view,r.parameters.distance_m, ...
                r.parameters.mc_count,nt,sum(Sv,'all')/mean(pb),sqrt(mean(dn.^2)),max(dn), ...
                'VariableNames',{'study','seed','view','distance_m','mc_count','frames', ...
                'halo_share_in_view','delta_rms_m','delta_max_m'}); %#ok<AGROW>
            fprintf('CROP %s seed %d %s delta_rms %.1f um max %.1f um\n',items{i,1},r.wave_seeds(k),view, ...
                1e6*sqrt(mean(dn.^2)),1e6*max(dn));
        end
    end
    clear r B Bv
end
writetable(vertcat(rows{:}),fullfile(here,'结果','结果目录弱光研究真值偏移上界.csv'),'Encoding','UTF-8');
end
