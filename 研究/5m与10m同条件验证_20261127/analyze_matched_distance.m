function analyze_matched_distance()
% Compare identical frame numbers for matched wave seeds at both distances.
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'receiver_source'),'-begin');
distances = [5 10];
noise_ua = [0.4 2];
cases = cell(1,2);
scatter = cell(1,2);
waveChecks = cell(1,2);
for d = 1:2
    path = strtrim(fileread(fullfile(root,sprintf('案例路径_%dm.txt',distances(d)))));
    imported = uwld_load_results(string(path));
    cases{d} = imported{1};
    r = cases{d};
    s = r.scattering;
    % Frozen estimator records NEE exit-point power in 0.55 mm and 3 mm disks.
    nee = vertcat(s.diagnostics.histories_w);
    bySeed = reshape(sum(reshape(nee(:,4:5),r.parameters.packets,[],2),1),[],2);
    neeMean = mean(bySeed,1);
    neeSE = std(bySeed,0,1)/sqrt(numel(s.seed_ids));
    outside = abs(r.x_m) >= 10e-3;
    edgeMask = outside(:) | outside(:).';
    ns = numel(r.wave_seeds);
    edgeShare = zeros(ns,1);
    for k = 1:ns
        wave = reshape(r.waves{k}.ballistic_map_w,numel(edgeMask),[]);
        edgeShare(k) = max(sum(wave(edgeMask(:),:),1)./sum(wave,1));
    end
    waveChecks{d} = table(repmat(distances(d),ns,1),r.wave_seeds(:), ...
        cellfun(@(w) w.centroid_rms_m,r.series(:)), ...
        cellfun(@(w) w.mean_width_m(1),r.series(:)), ...
        cellfun(@(w) w.mean_width_m(2),r.series(:)), ...
        cellfun(@(w) w.max_unattenuated_power_error_rel,r.series(:)),edgeShare, ...
        'VariableNames',{'distance_m','wave_seed','centroid_rms_m','mean_width_x_m', ...
        'mean_width_y_m','relative_fft_power_error','max_ballistic_outer_2mm_share'});
    scatter{d} = table(distances(d),numel(s.seed_ids),r.parameters.packets, ...
        s.relative_l2_se,s.relative_half_l2_se,mean(s.window_by_seed_w), ...
        std(s.window_by_seed_w)/sqrt(numel(s.seed_ids)), ...
        s.aperture_w(1),std(s.aperture_by_seed_w(:,1))/sqrt(numel(s.seed_ids)), ...
        s.aperture_w(2),std(s.aperture_by_seed_w(:,2))/sqrt(numel(s.seed_ids)), ...
        neeMean(2),neeSE(2),neeMean(1),neeSE(1),r.execution.elapsed_s, ...
        'VariableNames',{'distance_m','mc_seeds','parents_each','L2_SE_native_rel', ...
        'L2_SE_half_rel','window_w','window_SE_w','R3mm_native_w','R3mm_native_SE_w', ...
        'R0p55mm_native_w','R0p55mm_native_SE_w','R3mm_NEE_w','R3mm_NEE_SE_w', ...
        'R0p55mm_NEE_w','R0p55mm_NEE_SE_w','optical_elapsed_s'});
end
p = cellfun(@(r) rmfield(r.parameters,{'distance_m','mc_seed'}),cases,'UniformOutput',false);
assert(isequal(p{1},p{2}) && isequal(cases{1}.wave_seeds,cases{2}.wave_seeds));
n = numel(cases{1}.wave_seeds);
betaQuantile = betaincinv(0.05,(n-1)/2,0.5);
t95 = sqrt((n-1)*(1/betaQuantile-1));
R = cases{1}.aperture_radii_m;
rows = cell(n,2,2,numel(noise_ua));
frames = cell(n,2);
for w = 1:n
    tracking = cellfun(@(r) uwld_current_replay_data(r,w,"medium"),cases,'UniformOutput',false);
    common = tracking{1}.included & tracking{2}.included;
    m = find(tracking{1}.methods=="previous");
    assert(nnz(common)>=2);
    for d = 1:2
        t = tracking{d};
        power = reshape(t.power_w(:,m,:),numel(common),1,[]);
        dist = distances(d);
        radius_mm = R*1000;
        frames{w,d} = table(repmat(dist,numel(common),1),repmat(t.seed,numel(common),1), ...
            t.frame0,t.time_s,t.included,common,power(:,1,1),power(:,1,2), ...
            'VariableNames',{'distance_m','wave_seed','frame0','time_s','case_valid','paired_valid','R3mm_w','R0p55mm_w'});
        for j = 1:numel(noise_ua)
            c = uwld_receiver_settings(cases{d}.parameters);
            c.decision_noise_rms_a = 1e-6*noise_ua(j);
            o = uwld_replay_ook(power,t.frame0,t.seed,common,t.fps,t.input_w,c);
            l = uwld_replay_ook_ldpc(power,t.frame0,t.seed,common,t.fps,t.input_w,'1/2',c);
            for a = 1:2
                v = power(common,1,a);
                avg = mean(v);
                si = var(v,1)/avg^2;
                rows{w,d,a,j} = table(dist,t.seed,radius_mm(a),noise_ua(j),nnz(t.included),nnz(common), ...
                    avg,std(v,1),si,o.total_errors(a),o.total_payload_bits,l.total_errors_uncoded(a), ...
                    l.config.coded_bits,l.total_errors_ldpc(a),l.config.info_bits, ...
                    l.codeword_failures(a),l.config.codewords, ...
                    'VariableNames',{'distance_m','wave_seed','radius_mm','noise_uA','case_valid_frames','paired_frames', ...
                    'mean_w','sd_w','scintillation','ook_errors','ook_bits','pre_ldpc_errors','coded_bits', ...
                    'ldpc_errors','info_bits','failed_codewords','codewords'});
            end
        end
        fprintf('REPLAY_DONE %g m, wave %d, %d matched frames\n',dist,t.seed,nnz(common));
    end
end
T = vertcat(rows{:});
T.ook_ber = T.ook_errors./T.ook_bits;
T.ldpc_ber = T.ldpc_errors./T.info_bits;
S = vertcat(scatter{:});
writetable(T,fullfile(root,'逐种子双孔径功率与误码.csv'),'Encoding','UTF-8');
writetable(vertcat(frames{:}),fullfile(root,'配对逐帧功率.csv'),'Encoding','UTF-8');
writetable(S,fullfile(root,'散射精度.csv'),'Encoding','UTF-8');
writetable(vertcat(waveChecks{:}),fullfile(root,'波动诊断.csv'),'Encoding','UTF-8');
summary = cell(2,2,2);
paired = cell(2,2);
for a = 1:2
    for j = 1:2
        mask = T.radius_mm==R(a)*1000 & T.noise_uA==noise_ua(j);
        v5 = sortrows(T(mask & T.distance_m==5,:),'wave_seed');
        v10 = sortrows(T(mask & T.distance_m==10,:),'wave_seed');
        assert(isequal(v5.wave_seed,v10.wave_seed) && isequal(v5.paired_frames,v10.paired_frames));
        delta = [v10.mean_w-v5.mean_w, v10.scintillation-v5.scintillation, ...
            v10.ook_ber-v5.ook_ber,v10.ldpc_ber-v5.ldpc_ber];
        mu = mean(delta);
        h = t95*std(delta)/sqrt(n);
        paired{a,j} = table(repmat(R(a)*1000,4,1),repmat(noise_ua(j),4,1), ...
            ["mean_w";"scintillation";"ook_ber";"ldpc_ber"],mu',mu'-h',mu'+h', ...
            'VariableNames',{'radius_mm','noise_uA','metric_10m_minus_5m','paired_mean','lower95','upper95'});
        for d = 1:2
            v = T(mask & T.distance_m==distances(d),:);
            assert(height(v)==n);
            summary{d,a,j} = table(distances(d),R(a)*1000,noise_ua(j),n,sum(v.paired_frames), ...
                mean(v.mean_w),mean(v.scintillation),sum(v.ook_errors),sum(v.ook_bits), ...
                sum(v.ook_errors)/sum(v.ook_bits),sum(v.ldpc_errors),sum(v.info_bits), ...
                sum(v.ldpc_errors)/sum(v.info_bits),sum(v.failed_codewords),sum(v.codewords), ...
                'VariableNames',{'distance_m','radius_mm','noise_uA','wave_seeds','frame_total', ...
                'mean_w_seed_equal','scintillation_seed_equal','ook_errors','ook_bits','ook_ber', ...
                'ldpc_errors','info_bits','ldpc_ber','failed_codewords','codewords'});
        end
    end
end
U = vertcat(summary{:});
writetable(U,fullfile(root,'配对汇总.csv'),'Encoding','UTF-8');
writetable(vertcat(paired{:}),fullfile(root,'配对差与种子间95区间.csv'),'Encoding','UTF-8');
plot_results(U,root,R,noise_ua);
disp(U);
disp(S);
fprintf('MATCHED_DISTANCE_PASS\n');
end

function plot_results(U,root,R,noise)
f = figure('Visible','off','Position',[50 50 1130 650]);
clean = onCleanup(@() close(f));
tiledlayout(f,2,2,'TileSpacing','compact');
set(f,'DefaultAxesFontName','Microsoft YaHei','DefaultTextFontName','Microsoft YaHei');
for a = 1:2
    v = U(U.radius_mm==1000*R(a) & U.noise_uA==noise(1),:);
    ax = nexttile(a);
    bar(ax,[5 10],1e6*v.mean_w_seed_equal,0.45,'FaceColor',[0.08 .45 .49]);
    xticks(ax,[5 10]); xlabel(ax,'传播距离 (m)'); ylabel(ax,'接收功率 (µW)');
    title(ax,sprintf('半径 %g mm · 沿用上一帧',1000*R(a))); grid(ax,'on');
    ax = nexttile(a+2);
    vals = zeros(2,4);
    for k = 1:2
        v = U(U.radius_mm==1000*R(a) & U.noise_uA==noise(k),:);
        vals(:,2*k-1:2*k) = 100*[v.ook_ber v.ldpc_ber];
    end
    bar(ax,[5 10],vals,'grouped');
    xticks(ax,[5 10]); xlabel(ax,'传播距离 (m)'); ylabel(ax,'误码率 (%)'); grid(ax,'on');
    legend(ax,{'OOK 0.4 µA','LDPC 0.4 µA','OOK 2 µA','LDPC 2 µA'},'Location','northwest');
    title(ax,sprintf('半径 %g mm · 双噪声档',1000*R(a)));
end
sgtitle(f,'同条件 5 m／10 m 水下激光接收仿真');
exportgraphics(f,fullfile(root,'距离对照.png'),'Resolution',160);
end
