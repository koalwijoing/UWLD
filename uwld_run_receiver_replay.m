function folder = uwld_run_receiver_replay()
% 5 m 接收端联合回放，共同有效帧上比较固定、保持和一步匀速预测。
root = fileparts(mfilename('fullpath'));
oldDir = fullfile(root,'结果','OOK波形_20261124_181136_454');
oldName = '逐帧误码.csv';
manifest = jsondecode(fileread(fullfile(oldDir,'运行协议.json'),Encoding="UTF-8"));
entry = manifest.output_versions(strcmp({manifest.output_versions.file},oldName));
assert(strcmp(manifest.status,'complete') && isscalar(entry) ...
    && strcmp(entry.sha256,digest_file(fullfile(oldDir,oldName))),'既有 OOK 参考文件指纹不符。');
reference = readtable(fullfile(oldDir,oldName),'TextType','string','Encoding','UTF-8');
seeds = 638000:638004;
level = 6;
dose = "medium";
names = ["固定孔径","上一帧保持","一步匀速预测"];
thresholdW = 2*sqrt(2)*2e-6*erfcinv(.2)/(.3*.8); % 既有示例噪声下理想条件 BER=0.1
frames = cell(numel(seeds),1);
series = cell(numel(seeds),1);
sources = cell(numel(seeds),1);
matched = 0;
maxPowerDelta = 0;
maxThresholdDelta = 0;
for j = 1:numel(seeds)
    s = uwld_receiver_session(level,seeds(j),dose);
    sources{j} = struct('wave_seed',seeds(j),'input',s.source);
    ok = find(s.included);
    assert(isequal(ok(:),(3:100)'),'共同有效帧偏离归档预期，请核对无效指令和越界孔径。');
    pieces = cell(3,2);
    summaries = cell(3,2);
    for a = 1:2
        for m = 1:3
            n = numel(ok);
            power = s.power_w(ok,m,a);
            cmd = s.command_xy_m(ok,:,m);
            truth = s.truth_xy_m(ok,:);
            errM = hypot(cmd(:,1)-truth(:,1),cmd(:,2)-truth(:,2));
            bitErrors = s.ook.errors(ok,m,a);
            pilotA = s.ook.threshold_a(ok,m,a);
            payload = s.ook.payload_bits;
            pieces{m,a} = table(repmat(s.seed,n,1),s.frame0(ok),s.time_s(ok), ...
                repmat(names(m),n,1),repmat(s.radii_m(a),n,1),truth(:,1),truth(:,2), ...
                cmd(:,1),cmd(:,2),errM,power,pilotA,bitErrors,repmat(payload,n,1),bitErrors/payload, ...
                'VariableNames',{'seed','frame0','time_s','method','radius_m','truth_x_m','truth_y_m', ...
                'command_x_m','command_y_m','pointing_error_m','power_w','threshold_a','bit_errors','payload_bits','ber'});
            summaries{m,a} = table(s.seed,names(m),s.radii_m(a),n,sqrt(mean(errM.^2))*1e6, ...
                mean(power)*1e6,mean(power<thresholdW),sum(bitErrors),n*payload,sum(bitErrors)/(n*payload), ...
                'VariableNames',{'seed','method','radius_m','frames','pointing_rms_um','power_uW', ...
                'low_power_fraction','bit_errors','payload_bits','ber'});
            if m <= 2
                oldMethods = ["fixed","delayed"];
                ref = reference(reference.seed==s.seed & abs(reference.radius_m-s.radii_m(a))<1e-12 ...
                    & reference.method==oldMethods(m),:);
                [found,k] = ismember(s.frame0(ok),ref.frame);
                assert(all(found) && all(bitErrors==ref.pilot_errors(k)), ...
                    '与归档共同帧的逐比特统计不匹配。');
                maxPowerDelta = max(maxPowerDelta,max(abs(power-ref.power_w(k))));
                maxThresholdDelta = max(maxThresholdDelta,max(abs(pilotA-ref.pilot_threshold_a(k))));
                matched = matched+n;
            end
        end
    end
    frames{j} = vertcat(pieces{:});
    series{j} = vertcat(summaries{:});
    fprintf('接收端联合回放已完成 %d / %d 个种子。\n',j,numel(seeds));
end
assert(maxPowerDelta<1e-15 && maxThresholdDelta<1e-17,'共同帧的功率或判决门限超过数值舍入容差。');
rows = vertcat(frames{:});
stats = vertcat(series{:});
% 以下区间使用五个配对波动种子的差值，每条序列内部有时间相关性。
tCritical = 2.7764451051977987; % t(4) 双侧 95%
pairRows = cell(2,3);
pairIndices = [1 2;2 3;1 3];
for a=1:2
    for k=1:3
        p = pairIndices(k,:);
        lhs = sortrows(stats(stats.method==names(p(1)) & stats.radius_m==s.radii_m(a),:),'seed');
        rhs = sortrows(stats(stats.method==names(p(2)) & stats.radius_m==s.radii_m(a),:),'seed');
        assert(isequal(lhs.seed,rhs.seed) && height(lhs)==numel(seeds),'配对种子不一致。');
        diff = rhs{:,{'pointing_rms_um','power_uW','ber'}}-lhs{:,{'pointing_rms_um','power_uW','ber'}};
        d = mean(diff,1); h = tCritical*std(diff,0,1)/sqrt(numel(seeds));
        pairRows{a,k} = table(s.radii_m(a),names(p(2)),names(p(1)),d(1),h(1),d(2),h(2),d(3),h(3), ...
            'VariableNames',{'radius_m','method','reference','pointing_delta_um','pointing_half95_um', ...
            'power_delta_uW','power_half95_uW','ber_delta','ber_half95'});
    end
end
pairs = vertcat(pairRows{:});
folder = fullfile(root,'结果',"接收端联合回放_"+string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS')));
assert(~isfolder(folder),'结果目录已存在。');
mkdir(folder);
writetable(rows,fullfile(folder,'逐帧功率与误码.csv'),'Encoding','UTF-8');
writetable(stats,fullfile(folder,'各波动种子统计.csv'),'Encoding','UTF-8');
writetable(pairs,fullfile(folder,'跟踪方式配对差.csv'),'Encoding','UTF-8');
example_plot(s,50,folder);
write_report(folder,stats,pairs,names,s.radii_m,thresholdW,matched,maxPowerDelta,maxThresholdDelta);
src = {'uwld_receiver_session.m','uwld_replay_data.m','uwld_tracking.m','uwld_import_python.m', ...
    'uwld_localize.m','uwld_replay_ook.m','uwld_run_receiver_replay.m'};
versions = struct('file',src,'sha256',cellfun(@(x)digest_file(fullfile(root,x)),src,'UniformOutput',false));
files = dir(folder); files = {files(~[files.isdir]).name};
outputs = struct('file',files,'sha256',cellfun(@(x)digest_file(fullfile(folder,x)),files,'UniformOutput',false));
meta = struct('status','complete','matlab_version',version,'level',level,'dose',dose,'seeds',seeds, ...
    'radii_m',s.radii_m,'dt_s',.04,'bit_rate',1e6,'pilot_bits',128,'payload_bits_per_frame',s.ook.payload_bits, ...
    'archived_common_rows',matched,'reference_csv_sha256',entry.sha256,'low_power_threshold_w',thresholdW, ...
    'source_versions',versions,'output_versions',outputs,'optical_sources',{sources});
fid = fopen(fullfile(folder,'运行协议.json'),'w','n','UTF-8');
assert(fid>=0,'无法打开运行协议。');
c = onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'%s\n',jsonencode(meta,'PrettyPrint',true));
fprintf('RECEIVER_REPLAY_OUTPUT=%s\n',folder);
end

function example_plot(s,f,folder)
p = s.ook.preview; m = 3; a = 1;
fig = figure('Visible','off','Color','w','Position',[40 40 1250 850]);
release = onCleanup(@()close(fig)); %#ok<NASGU>
tiledlayout(fig,3,2,'Padding','compact','TileSpacing','compact');
ax=nexttile(1,[2 1]); axisMM=s.camera_axis_m*1e3;
imagesc(ax,axisMM,axisMM,s.camera_e(:,:,f)); axis(ax,'xy','image'); colormap(ax,'parula');
hold(ax,'on'); ctr = s.command_xy_m(f,:,m)*1e3; ref = s.truth_xy_m(f,:)*1e3; ang=linspace(0,2*pi,150);
plot(ax,ctr(1)+.55*cos(ang),ctr(2)+.55*sin(ang),'w-','LineWidth',1.3,'DisplayName','预测圆孔');
plot(ax,ref(1),ref(2),'m+','MarkerSize',12,'LineWidth',2,'DisplayName','参考光心');
xlim(ax,[-3 3]);ylim(ax,[-3 3]); cb=colorbar(ax);cb.Label.String='相机读数（电子数）';
xlabel(ax,'x (mm)');ylabel(ax,'y (mm)');title(ax,sprintf('接收光斑，第 %d 帧，局部放大',f));
legend(ax,'Location','southoutside','Orientation','horizontal','Color',[.15 .18 .24],'TextColor','w');
for j=1:2
    ax=nexttile(j*2);lines=plot(ax,s.time_s(s.included),s.power_w(s.included,:,j)*1e6,'LineWidth',1.15);
    lines(2).LineStyle='--';lines(3).LineStyle='-.';
    hold(ax,'on');xline(ax,s.time_s(f),'k:','HandleVisibility','off');
    title(ax,sprintf('半径 %.2g mm 的孔径功率',s.radii_m(j)*1e3));xlabel(ax,'时间 (s)');ylabel(ax,'功率 (µW)');
    if j==1, legend(ax,{'固定','上一帧','匀速预测'},'Location','best','Orientation','horizontal'); end
    grid(ax,'on');
end
ax=nexttile(5,[1 2]); t=p.bit_time_us(:); tx=p.tx_bit(:,f); bad=logical(p.error(:,f,m,a));
plot(ax,p.sample_time_us,p.rx_a(:,f,m,a)*1e6,'Color',[.20 .48 .68],'DisplayName','接收电流');
hold(ax,'on');plot(ax,t,p.decision_a(:,f,m,a)*1e6,'ko','MarkerSize',3.5,'DisplayName','积分判决点');
yline(ax,s.ook.threshold_a(f,m,a)*1e6,'--','DisplayName','导频门限');
plot(ax,t(bad),p.decision_a(bad,f,m,a)*1e6,'rx','LineWidth',1.9,'MarkerSize',9,'DisplayName','判错位');
lim=ylim(ax); pad=diff(lim)*.1; ylim(ax,[lim(1)-2*pad,lim(2)+pad]);
text(ax,t,repmat(lim(1)-pad,numel(t),1),string(double(tx)), ...
    'HorizontalAlignment','center','FontWeight','bold');
title(ax,'同一帧的 OOK 接收电流，底部数字为发送比特（0.55 mm，匀速预测）');
xlabel(ax,'所选帧内时间 (µs)');ylabel(ax,'电流 (µA)');legend(ax,'Location','northoutside','Orientation','horizontal');
grid(ax,'on');sgtitle(fig,sprintf('5 m 接收端联合回放  ·  6 级子谐波  ·  种子 %d  ·  t = %.2f s',s.seed,s.time_s(f)));
exportgraphics(fig,fullfile(folder,'光斑功率与OOK联合示例.png'),'Resolution',150);
end

function write_report(folder,stats,pairs,names,radii,thresholdW,matched,powerDelta,thresholdDelta)
fid=fopen(fullfile(folder,'接收端联合回放报告.md'),'w','n','UTF-8');assert(fid>=0);
c=onCleanup(@()fclose(fid)); %#ok<NASGU>
fprintf(fid,'# 5 m 接收端联合回放\n\n');
fprintf(fid,'使用 6F 的 532 nm、5 m、6 级子谐波光场和静态平均散射光晕。五个波动种子为 638000–638004，相机为中信号档、25 帧/秒。每个种子取第 3–100 帧，共 98 个共同时间点。光功率按原生网格与实际圆孔的相交面积计算。\n\n');
fprintf(fid,'固定方式将圆孔放在光轴，上一帧保持使用过去的光心观测，匀速预测根据最近观测到的位移提前 40 ms 瞄准。参考光心仅参与评分。波形采用 1 Mb/s 未编码 NRZ-OOK，每个比特 4 次采样，128 比特导频确定电流门限，39,872 个数据比特计入误码。同一时刻的六组对照共用比特和电流噪声。\n\n');
fprintf(fid,'| 半径 (mm) | 方式 | 指向 RMS (µm) | 平均功率 (µW) | 低功率帧 (%%) | 错误数 / 总数据比特 | BER |\n|---:|---|---:|---:|---:|---:|---:|\n');
for a=1:numel(radii)
    for m=1:numel(names)
        z=stats(stats.radius_m==radii(a) & stats.method==names(m),:);
        fprintf(fid,'| %.2g | %s | %.3f | %.5f | %.3f | %d / %d | %.8g |\n', ...
            radii(a)*1e3,names(m),mean(z.pointing_rms_um),mean(z.power_uW),100*mean(z.low_power_fraction), ...
            sum(z.bit_errors),sum(z.payload_bits),sum(z.bit_errors)/sum(z.payload_bits));
    end
end
fprintf(fid,'\n低功率指孔径功率低于 %.4f µW。该示例门限由已知增益、理想中点判决且条件 BER 为 0.1 的模型给出。统计表中的误码来自实际逐比特导频门限判决。\n\n',thresholdW*1e6);
for a=1:numel(radii)
    z=pairs(pairs.radius_m==radii(a) & pairs.method==names(3) & pairs.reference==names(2),:);
    fprintf(fid,'- %.2g mm 半径，匀速预测减去上一帧保持的功率差为 %+.5f ± %.5f µW，BER 差为 %+.6g ± %.6g。\n', ...
        radii(a)*1e3,z.power_delta_uW,z.power_half95_uW,z.ber_delta,z.ber_half95);
end
fprintf(fid,'\n± 为基于五个独立波动种子配对差值的近似 95%% t 区间半宽。波动种子共用散射背景，帧间有相关性。固定和保持的 %d 条共同记录与既有 OOK 归档逐帧核对，误码数全部一致，功率最大差 %.3g W，导频门限最大差 %.3g A。\n\n',matched,powerDelta,thresholdDelta);
fprintf(fid,'这一回放使用理想符号定时、分帧平坦增益、等效判决噪声 2 µA 与理想位置执行。真实接收带宽、定时恢复、执行器动态及纠错编码需要另外验证。图中所示 24 个比特用于查看判决过程。\n\n![同一帧接收端联合回放](光斑功率与OOK联合示例.png)\n');
end

function hex = digest_file(file)
fid=fopen(file,'rb');assert(fid>=0,'无法读取 %s。',file);
c=onCleanup(@()fclose(fid)); %#ok<NASGU>
digest=java.security.MessageDigest.getInstance('SHA-256');
while ~feof(fid)
    x=fread(fid,2^20,'*int8');
    if ~isempty(x), digest.update(x); end
end
hex=lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
end
