function folder = uwld_run_delay_study()
% 5 m 低频补偿归档的双孔径跟踪延迟对照。
root = fileparts(mfilename('fullpath'));
source = "E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j";
oldFolder = fullfile(root,'结果','跟踪与OOK_20261124_163846_486_tpd316f054_e1ba_455c_a097_b56e897af984');
oldFile = fullfile(oldFolder,'逐帧跟踪与BER.csv');
oldProtocolPath = fullfile(oldFolder,'运行协议.json');
oldProtocol = jsondecode(fileread(oldProtocolPath,Encoding="UTF-8"));
oldEntry = oldProtocol.output_versions(strcmp({oldProtocol.output_versions.file},'逐帧跟踪与BER.csv'));
oldHash = sha256(oldFile);
assert(strcmp(oldProtocol.status,'complete') && isscalar(oldEntry) && ...
    strcmp(oldEntry.sha256,oldHash),'旧 40 ms 回放未通过指纹检查。');
cfg = struct('level',6,'wave_seeds',638000:638004,'delays_frames',1:3,'sample_s',.04, ...
    'radii_m',[.00055 .003],'methods',["fixed","ideal","delayed","delayed_2_frames","delayed_3_frames"], ...
    'method_labels',["固定","理想居中","40 ms","80 ms","120 ms"], ...
    'dose',"medium",'fixed_low_fraction',.10,'camera_base_noise_seed',650671,'tx_on_w',.001, ...
    'detector',oldProtocol.detector,'waveform_rate_bps',1e6,'waveform_samples_per_bit',4, ...
    'waveform_pilot_reservation',128,'waveform_seed_base',837511);
fprintf('Verifying and importing 6F archive...\n');
runs = uwld_import_python(source);
r = runs{3};
clear runs
assert(r.parameters.subharmonic_levels==cfg.level && r.parameters.distance_m==5 && ...
    r.parameters.input_w==cfg.tx_on_w && isequal(r.wave_seeds(:),cfg.wave_seeds(:)) && ...
    numel(r.time_s)==100 && max(abs(diff(r.time_s)-cfg.sample_s))<1e-12 && ...
    max(abs(sort(r.aperture_radii_m)-cfg.radii_m))<1e-12, '6F 归档与本次对照配置不一致。');

block = cell(size(cfg.wave_seeds));
for s = 1:numel(cfg.wave_seeds)
    track = uwld_tracking(r,s,cfg.dose,cfg.delays_frames);
    block{s} = track.rows;
    fprintf('Tracking seed %d complete.\n',cfg.wave_seeds(s));
end
raw = sortrows(vertcat(block{:}),{'radius_m','method','seed','frame'});
sourceHashes = r.imported_python;
clear r track
baseline = readtable(oldFile,'TextType','string','Encoding','UTF-8');
[raw,validation] = verify_commands(raw,baseline,cfg);
channel = uwld_ook(raw,cfg.tx_on_w,cfg.detector);
[frames,seedStats,summary,paired] = measure(channel.rows,cfg);
waveform = waveform_check(frames,cfg);
assert(all(abs(waveform.waveform_ber-waveform.analytic_ber)<= ...
    6*waveform.conditional_ber_se+1./waveform.payload_bits),'OOK 波形抽查未复现解析 BER。');

stamp = string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS'));
folder = fullfile(root,'结果',"跟踪延迟_"+stamp);
assert(~isfolder(folder),'输出目录已存在。');
mkdir(folder);
writetable(frames,fullfile(folder,'逐帧延迟回放.csv'),'Encoding','UTF-8');
writetable(seedStats,fullfile(folder,'五种子各方案统计.csv'),'Encoding','UTF-8');
writetable(summary,fullfile(folder,'双孔径汇总.csv'),'Encoding','UTF-8');
writetable(paired,fullfile(folder,'配对增益与误码差.csv'),'Encoding','UTF-8');
writetable(waveform,fullfile(folder,'OOK波形核对.csv'),'Encoding','UTF-8');
plot_at_a_glance(folder,summary,cfg);
write_report(folder,cfg,summary,paired,validation,waveform);

files = dir(folder);
names = {files(~[files.isdir]).name};
versions = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(folder,name))), ...
    names,'UniformOutput',false);
files = {'uwld_run_delay_study.m','uwld_import_python.m','uwld_tracking.m','uwld_localize.m','uwld_ook.m'};
sourceVersions = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(root,name))),...
    files,'UniformOutput',false);
protocol = struct('status','complete','matlab_version',version,'config',cfg,'archive_hashes',sourceHashes, ...
    'previous_tracking_csv',oldFile,'previous_tracking_csv_sha256',oldHash,'matching_checks',validation, ...
    'camera_time_policy','Commands use past noisy centroid. Held commands retain their true source frame.', ...
    'low_power_mask','Within each seed and aperture, the ceil(10 percent) lowest fixed power frames, ties by frame number.', ...
    'uncertainty','95 percent t(4) intervals over paired wave seeds, conditional on the common static average scatter map.', ...
    'source_versions',{sourceVersions},'output_versions',{versions});
file = fopen(fullfile(folder,'运行协议.json'),'w','n','UTF-8');
assert(file>=0,'无法写入运行协议。');
closer = onCleanup(@() fclose(file)); %#ok<NASGU>
fprintf(file,'%s\n',jsonencode(protocol,'PrettyPrint',true));
fprintf('TRACKING_DELAY_OUTPUT=%s\n',folder);
end

function [data,checks] = verify_commands(data,old,c)
data.delay_frames = NaN(height(data),1);
data.delay_frames(data.method=="ideal") = 0;
for d = c.delays_frames
    take = data.method==c.methods(d+2);
    data.delay_frames(take) = d;
    included = take & data.included;
    fresh = included & ~data.held_after_invalid;
    known = included & isfinite(data.command_source_frame);
    assert(all(data.frame(fresh)-data.command_source_frame(fresh)==d) && ...
        all(data.frame(known)-data.command_source_frame(known)>=d), ...
        '跟踪指令引用了错误帧或未来帧。');
    commands = data(known & data.radius_m==c.radii_m(1),:);
    camera = data(data.method=="fixed" & data.radius_m==c.radii_m(1),:);
    fs = camera(:,{'seed','frame','camera_estimate_x_m','camera_estimate_y_m'});
    fs = renamevars(fs,'frame','command_source_frame');
    paired = innerjoin(commands,fs,'Keys',{'seed','command_source_frame'}, ...
        'LeftVariables',{'seed','command_source_frame','command_x_m','command_y_m'}, ...
        'RightVariables',{'camera_estimate_x_m','camera_estimate_y_m'});
    assert(height(paired)==height(commands) && ...
        all(paired.command_x_m==paired.camera_estimate_x_m & paired.command_y_m==paired.camera_estimate_y_m), ...
        '跟踪指令与指定带噪质心不一致。');
end
keys = {'radius_m','method','seed','frame'};
use = ismember(data.method,c.methods(1:3));
a = data(use,:);
b = old(old.level==c.level,:);
a = sortrows(a,keys);
b = sortrows(b,keys);
assert(isequal(a(:,keys),b(:,keys)), '历史 40 ms 回放的索引不一致。');
powerDiff = max(abs(a.power_w-b.power_w));
xyDiff = max(abs([a.command_x_m-b.command_x_m,a.command_y_m-b.command_y_m]),[],'all');
assert(powerDiff<=1e-15 && xyDiff<=1e-13, '默认固定、理想或者 40 ms 结果与归档不一致。');
assert(all(data.included==(data.frame>=max(c.delays_frames))), ...
    '共同帧掩码异常。需先检查是否有孔径出界、缺帧或无效质心。');
checks = struct('archive_replayed_rows',height(a),'max_old_power_difference_w',powerDiff, ...
    'max_old_command_difference_m',xyDiff,'included_rows',nnz(data.included), ...
    'held_rows_with_data',nnz(data.included & data.held_after_invalid), ...
    'guide_missing_in_included_rows',nnz(data.included & ~data.camera_estimate_valid));
end

function [data,seedStats,summary,paired] = measure(data,c)
data.in_fixed_low_power_set = false(height(data),1);
parts = cell(numel(c.wave_seeds),numel(c.radii_m),numel(c.methods));
for i = 1:numel(c.wave_seeds)
    seed = c.wave_seeds(i);
    for a = 1:numel(c.radii_m)
        group = data.included & data.seed==seed & data.radius_m==c.radii_m(a);
        fixed = sortrows(data(group & data.method=="fixed",:),{'power_w','frame'});
        assert(height(fixed)==97,'每组应有 97 帧。');
        nLow = ceil(c.fixed_low_fraction*height(fixed));
        lowFrames = fixed.frame(1:nLow);
        data.in_fixed_low_power_set(group & ismember(data.frame,lowFrames)) = true;
        for m = 1:numel(c.methods)
            frame = sortrows(data(group & data.method==c.methods(m),:),'frame');
            assert(isequal(frame.frame,sort(fixed.frame)), '跟踪对照帧不配对。');
            low = frame(frame.in_fixed_low_power_set,:);
            assert(height(low)==nLow,'低功率帧掩码不一致。');
            power = mean(frame.power_w);
            stdev = std(frame.power_w,1);
            parts{i,a,m} = table(seed,c.radii_m(a),c.methods(m),height(frame),nLow,power,stdev, ...
                (stdev/power)^2,sqrt(mean(frame.pointing_error_m.^2)),mean(frame.conditional_ber), ...
                mean(low.power_w),mean(low.conditional_ber),mean(frame.command_age_s,'omitnan'), ...
                nnz(frame.held_after_invalid), ...
                'VariableNames',{'seed','radius_m','method','n_frames','n_low_frames','mean_power_w', ...
                'sd_power_w','scintillation','pointing_rms_m','mean_ber','low_mean_power_w','low_mean_ber', ...
                'mean_command_age_s','held_frames'});
        end
    end
end
seedStats = vertcat(parts{:});
means = cell(numel(c.radii_m),numel(c.methods));
comparisons = cell(numel(c.radii_m),6);
for a = 1:numel(c.radii_m)
    group = seedStats(seedStats.radius_m==c.radii_m(a),:);
    fixed = sortrows(group(group.method=="fixed",:),'seed');
    fast = sortrows(group(group.method=="delayed",:),'seed');
    for m = 1:numel(c.methods)
        v = sortrows(group(group.method==c.methods(m),:),'seed');
        assert(isequal(v.seed,c.wave_seeds(:)),'五种子配对索引异常。');
        [x,xd] = stat(v.pointing_rms_m);
        [p,pd] = stat(v.mean_power_w);
        [e,ed] = stat(v.mean_ber);
        [pl,pld] = stat(v.low_mean_power_w);
        [el,eld] = stat(v.low_mean_ber);
        means{a,m} = table(c.radii_m(a),c.methods(m),5,min(v.n_frames),min(v.n_low_frames), ...
            x,xd,p,pd,mean(v.scintillation),e,ed,pl,pld,el,eld,...
            'VariableNames',{'radius_m','method','wave_seed_count','frames_per_seed','low_frames_per_seed', ...
            'pointing_rms_m','pointing_ci95_half_m','mean_power_w','power_ci95_half_w','mean_scintillation', ...
            'mean_ber','ber_ci95_half','low_mean_power_w','low_power_ci95_half_w','low_mean_ber','low_ber_ci95_half'});
        if m>1
            comparisons{a,m-1} = pair(v,fixed);
        end
        if m>=4
            comparisons{a,m+1} = pair(v,fast);
        end
    end
end
summary = sortrows(vertcat(means{:}),'radius_m');
paired = sortrows(vertcat(comparisons{:}),'radius_m');
end

function z = pair(s,ref)
assert(isequal(s.seed,ref.seed),'配对统计的波动种子不一致。');
[p,dp] = stat(s.mean_power_w-ref.mean_power_w);
[x,dx] = stat(s.pointing_rms_m-ref.pointing_rms_m);
[ber,db] = stat(s.mean_ber-ref.mean_ber);
[lo,dlo] = stat(s.low_mean_power_w-ref.low_mean_power_w);
[lb,dlb] = stat(s.low_mean_ber-ref.low_mean_ber);
z = table(s.radius_m(1),s.method(1),ref.method(1),p,dp,x,dx,ber,db,lo,dlo,lb,dlb, ...
    'VariableNames',{'radius_m','method','reference','power_difference_w','power_ci95_half_w', ...
    'pointing_difference_m','pointing_ci95_half_m','ber_difference','ber_ci95_half', ...
    'low_power_difference_w','low_power_ci95_half_w','low_ber_difference','low_ber_ci95_half'});
end

function [mu,half] = stat(values)
mu = mean(values);
assert(numel(values)==5 && all(isfinite(values)),'统计须使用五个有效波动种子。');
half = 2.7764451051978*std(values,0)/sqrt(numel(values));
end

function output = waveform_check(data,c)
methods = c.methods([1 3 5]);
nBits = round(c.sample_s*c.waveform_rate_bps)-c.waveform_pilot_reservation;
varianceNoise = c.detector.sigma_a;
parts = cell(numel(c.wave_seeds),numel(c.radii_m),numel(methods));
for j = 1:numel(c.wave_seeds)
    seed = c.wave_seeds(j);
    sequence = data(data.seed==seed & data.included,:);
    current = zeros(97,numel(c.radii_m),numel(methods));
    probability = zeros(size(current));
    for a = 1:numel(c.radii_m)
        for m = 1:numel(methods)
            s = sortrows(sequence(sequence.radius_m==c.radii_m(a) & sequence.method==methods(m),:),'frame');
            current(:,a,m) = s.on_current_a;
            probability(:,a,m) = s.conditional_ber;
        end
    end
    stream = RandStream('mt19937ar','Seed',c.waveform_seed_base+seed);
    errors = zeros(numel(c.radii_m),numel(methods));
    for f = 1:97
        bits = rand(stream,1,nBits)<.5;
        % 理想矩形符号内光电流恒定。先对 4 个噪声采样做积分，再加符号电流。
        noise = mean(varianceNoise*sqrt(c.waveform_samples_per_bit)* ...
            randn(stream,c.waveform_samples_per_bit,nBits),1);
        for a = 1:numel(c.radii_m)
            for m = 1:numel(methods)
                on = current(f,a,m);
                actual = on*double(bits)+noise;
                errors(a,m) = errors(a,m)+nnz((actual>=on/2)~=bits);
            end
        end
    end
    total = nBits*97;
    for a = 1:numel(c.radii_m)
        for m = 1:numel(methods)
            analytic = probability(:,a,m);
            conditionalSE = sqrt(nBits*sum(analytic.*(1-analytic)))/total;
            parts{j,a,m} = table(seed,c.radii_m(a),methods(m),total,errors(a,m), ...
                errors(a,m)/total,mean(analytic),conditionalSE, ...
                'VariableNames',{'seed','radius_m','method','payload_bits','error_bits', ...
                'waveform_ber','analytic_ber','conditional_ber_se'});
        end
    end
    fprintf('OOK check seed %d complete.\n',seed);
end
output = sortrows(vertcat(parts{:}),{'radius_m','method','seed'});
end

function plot_at_a_glance(folder,data,c)
fig = figure('Visible','off','Color','white','Position',[50 50 1230 720]);
closer = onCleanup(@() close(fig)); %#ok<NASGU>
layout = tiledlayout(fig,2,3,'Padding','compact','TileSpacing','compact');
ink = [0.15 0.37 0.65];
orange = [.78 .34 .15];
axisLabels = ["指向 RMS (µm)","接收功率 (µW)","条件 BER (%)"];
for a = 1:numel(c.radii_m)
    t = data(data.radius_m==c.radii_m(a),:);
    [matched,order] = ismember(c.methods,t.method);
    assert(all(matched),'绘图数据缺少延迟档。');
    t = t(order,:);
    average = [t.pointing_rms_m*1e6,t.mean_power_w*1e6,t.mean_ber*100];
    half = [t.pointing_ci95_half_m*1e6,t.power_ci95_half_w*1e6,t.ber_ci95_half*100];
    low = [t.low_mean_power_w*1e6,t.low_mean_ber*100];
    lowHalf = [t.low_power_ci95_half_w*1e6,t.low_ber_ci95_half*100];
    for m = 1:3
        ax = nexttile(layout);
        hold(ax,'on');
        offset = .09*(m>1);
        errorbar(ax,(1:5)-offset,average(:,m),half(:,m),'o','CapSize',5,'Color',ink, ...
            'MarkerFaceColor',ink,'LineWidth',1.3,'DisplayName','全部有效帧');
        if m>1
            errorbar(ax,(1:5)+offset,low(:,m-1),lowHalf(:,m-1),'s','CapSize',5,'Color',orange, ...
                'MarkerFaceColor',orange,'LineWidth',1.3,'DisplayName','固定孔径低功率帧');
        end
        if a==1 && m==2
            legend(ax,'Location','best','FontName','Microsoft YaHei');
        end
        ax.FontName='Microsoft YaHei';
        xticks(ax,1:5);
        xticklabels(ax,c.method_labels);
        xlim(ax,[.64 5.36]);
        grid(ax,'on');
        ylabel(ax,axisLabels(m));
        title(ax,sprintf('半径 %g mm',c.radii_m(a)*1e3));
    end
end
title(layout,'5 m 跟踪延迟对照 · 五个波动种子 · 误差线为近似 95% 区间', ...
    'FontName','Microsoft YaHei');
exportgraphics(fig,fullfile(folder,'双孔径跟踪延迟对照.png'),'Resolution',165);
end

function write_report(folder,c,s,paired,validation,waveform)
id = fopen(fullfile(folder,'跟踪延迟报告.md'),'w','n','UTF-8');
assert(id>=0,'无法写入跟踪延迟报告。');
closer = onCleanup(@() fclose(id)); %#ok<NASGU>
fprintf(id,['# 5 m 低频补偿光斑的跟踪延迟对照\n\n' ...
    '采用 6F 的 532 nm、6 级子谐波、25 fps 归档。固定孔径位于光轴，理想居中使用同帧无噪光强质心。' ...
    '40、80、120 ms 三种方案依次使用同一个带噪相机在第 1、2、3 个先前帧的质心。' ...
    '保持静态散射背景及圆孔面积积分方式一致。五种方法共同排除前 3 帧，每个波动种子使用 97 帧。' ...
    '如果上一可用导引帧的估计失效，程序保持上次指令并记录实际指令年龄。本轮保留帧中未更新的指令记录有 %d 条。\n\n' ...
    '低功率对照在每个种子、每种孔径内选固定方案功率最低的 10 帧并配对同一时刻。' ...
    '报告中的指向 RMS 是每条序列的 RMS，再对五个波动种子求均值。' ...
    '所有区间以五个配对波动种子为单位，条件于相同的散射背景和示例接收器。\n\n' ...
    '固定、理想和 40 ms 方案与历史逐帧归档已核对，最大孔径功率差 %.3g W。\n\n' ...
    '| 接收半径 (mm) | 方法 | 指向 RMS (µm) | 平均功率 (µW) | 平均 BER | 低功率帧平均功率 (µW) | 低功率帧 BER |\n' ...
    '| ---: | --- | ---: | ---: | ---: | ---: | ---: |\n'], ...
    validation.held_rows_with_data,validation.max_old_power_difference_w);
for a = 1:numel(c.radii_m)
    for m = 1:numel(c.methods)
        t = s(s.radius_m==c.radii_m(a) & s.method==c.methods(m),:);
        fprintf(id,'| %g | %s | %.4f | %.6f | %.7g | %.6f | %.7g |\n',t.radius_m*1e3,c.method_labels(m), ...
            t.pointing_rms_m*1e6,t.mean_power_w*1e6,t.mean_ber,t.low_mean_power_w*1e6,t.low_mean_ber);
    end
end
fprintf(id,['\n## 延迟增大时的变化\n\n' ...
    '| 半径 (mm) | 配对比较 | 平均功率差和 95%% 区间 (µW) | 低功率帧平均功率差 (µW) | BER 差 |\n' ...
    '| ---: | --- | ---: | ---: | ---: |\n']);
for a = 1:numel(c.radii_m)
    for j = 1:3
        method = c.methods(j+2);
        ref = "fixed";
        if j>1, ref = "delayed"; end
        t = paired(paired.radius_m==c.radii_m(a) & paired.method==method & paired.reference==ref,:);
        p = t.power_difference_w*1e6;
        d = t.power_ci95_half_w*1e6;
        fprintf(id,'| %g | %s − %s | %.6g [%.6g, %.6g] | %.6g | %.6g |\n', ...
            t.radius_m*1e3,c.method_labels(j+2),c.method_labels(c.methods==ref),p,p-d,p+d, ...
            t.low_power_difference_w*1e6,t.ber_difference);
    end
end
standardError = max(abs(waveform.waveform_ber-waveform.analytic_ber)./waveform.conditional_ber_se);
fprintf(id,['\n## OOK 口径\n\n' ...
    '三组代表方案为固定、40 ms 和 120 ms。用一百万比特每秒的理想矩形 OOK 和每符号 %d 个采样点，' ...
    '同时复现按帧平均的条件 BER。共 %d 个种子 × 半径 × 代表方案的统计均通过核对，' ...
    '最大差为 %.3g 个条件标准误。已知符号定时和逐帧理想中点阈值，等效判决噪声为 2 µA。' ...
    '延迟回放采用理想位置指令，执行器的速度、跟踪带宽和实际接收机噪声仍需标定。\n\n' ...
    '- [双孔径跟踪延迟对照](双孔径跟踪延迟对照.png)\n' ...
    '- [五种子各方案统计](五种子各方案统计.csv)\n' ...
    '- [配对增益与误码差](配对增益与误码差.csv)\n' ...
    '- [低功率配对和逐帧数据](逐帧延迟回放.csv)\n' ...
    '- [OOK 波形核对](OOK波形核对.csv)\n'],c.waveform_samples_per_bit,height(waveform),standardError);
end

function hex = sha256(file)
id = fopen(file,'rb');
assert(id>=0,'无法读取 %s。',file);
closer = onCleanup(@() fclose(id)); %#ok<NASGU>
digest = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(id)
    bytes = fread(id,2^20,'*int8');
    if ~isempty(bytes)
        digest.update(bytes);
    end
end
hex = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end

