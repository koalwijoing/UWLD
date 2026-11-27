function folder = uwld_run_cir_ook()
% 由 6C 归档建立 5 m 固定双孔径 CIR，比较同增益的单径和多径 OOK。
root = fileparts(mfilename('fullpath'));
archive = "E:/UWOC/uwoc_joint_channel/stage6c_mie_nee/results/formal_boc4lro9";
delivery = read_json(fullfile(archive,'delivery_sha256.json'));
provenance = read_json(fullfile(archive,'provenance.json'));
assert(strcmp(provenance.status,'complete') && ~provenance.smoke,'需要已完成的 6C 正式归档。');
[cfgHash,cfgFile] = verify_input(archive,delivery,"mc_physical_parameters.json");
p = read_json(cfgFile);
cfg = struct('seeds',639200:639204,'radii_m',[0.00055 0.003],'parents_per_seed',768000, ...
    'rates_bps',[1e6 1e8 1e9],'diagnostic_tails_ps',[1 10 100 1000], ...
    'bin_edges_ps',[0 logspace(-3,3,73) Inf], ...
    'detector',struct('responsivity_a_w',0.3,'coupling',0.8,'sigma_a',2e-6), ...
    'data_bits_per_seed',500000,'bit_noise_seed_base',831201,'c0_m_s',299792458, ...
    'absorption_m_inv',0.05,'scattering_m_inv',0.5);
assert(p.distance_m==5 && p.input_power_w==0.001 && p.fov_half_angle_deg==60 && ...
    p.receiver_radius_m==max(cfg.radii_m) && p.wavelength_m==532e-9, ...
    '6C 几何或发射配置已改变。');

[records,measurements,versions] = read_histories(archive,delivery,p,cfg);
[poolStats,bins,tailPlot] = describe_cir(records,p,cfg);
test = check_fractional_taps();
[bySeed,ook] = compare_ook(records,p,cfg);
assert(max(abs(bySeed.gain_closure_error))<1e-14,'多径系数与同功率单径的总增益不等。');

stamp = string(datetime('now','TimeZone','Asia/Shanghai','Format','yyyyMMdd_HHmmss_SSS'));
folder = fullfile(root,'结果',"CIR与OOK_"+stamp);
assert(~isfolder(folder),'输出目录已存在。');
mkdir(folder);
writetable(measurements,fullfile(folder,'各种子CIR及功率复核.csv'),'Encoding','UTF-8');
writetable(poolStats,fullfile(folder,'双孔径散射尾部.csv'),'Encoding','UTF-8');
writetable(bins,fullfile(folder,'时延分箱CIR.csv'),'Encoding','UTF-8');
writetable(bySeed,fullfile(folder,'各种子单径与多径OOK.csv'),'Encoding','UTF-8');
writetable(ook,fullfile(folder,'同功率OOK对照.csv'),'Encoding','UTF-8');
save(fullfile(folder,'接收时延与权重.mat'),'records','cfg','p','-v7');
plots(folder,bins,tailPlot,ook,cfg);
write_report(folder,p,cfg,measurements,poolStats,ook);
files = dir(folder);
names = {files(~[files.isdir]).name};
hashes = cellfun(@(name) struct('file',name,'sha256',sha256(fullfile(folder,name))), ...
    names,'UniformOutput',false);
protocol = struct('status','complete','matlab_version',version,'config',cfg,'physical_parameters',p, ...
    'archive',archive,'archive_manifest_sha256',sha256(fullfile(archive,'delivery_sha256.json')), ...
    'archive_physical_sha256',cfgHash,'checked_inputs',{versions}, ...
    'analysis_script_sha256',sha256(fullfile(root,'uwld_run_cir_ook.m')), ...
    'limits','5 m, static incoherent power CIR, archived group index, ideal rectangular NRZ and matched symbol timing', ...
    'binning','CIR figure uses log delay bins. OOK uses original delay weights and exact NRZ overlap without these bins.', ...
    'max_power_residual_w',max(measurements.max_abs_power_residual_w), ...
    'fractional_taps_validation',test,'output_versions',{hashes});
out = fopen(fullfile(folder,'运行协议.json'),'w','n','UTF-8');
assert(out>=0,'无法写入运行协议。');
cleanup = onCleanup(@() fclose(out)); %#ok<NASGU>
fprintf(out,'%s\n',jsonencode(protocol,'PrettyPrint',true));
fprintf('CIR_OUTPUT=%s\n',folder);
end

function [records,stats,versions] = read_histories(archive,delivery,p,cfg)
fields = {'final_position_m','final_direction','scatter_count','path_length_m', ...
    'remaining_weight','exit_status','arrival_time_s'};
records = cell(numel(cfg.seeds),numel(cfg.radii_m));
rows = cell(size(records));
versions = cell(numel(cfg.seeds),3);
labels = ["0.55mm","3mm"];
for s = 1:numel(cfg.seeds)
    seed = cfg.seeds(s);
    prefix = string(sprintf('N%d/seed%d/',cfg.parents_per_seed,seed));
    [nh,file] = verify_input(archive,delivery,prefix+"terminal_histories.npz");
    [sh,statsFile] = verify_input(archive,delivery,prefix+"run_statistics.json");
    [th,transportFile] = verify_input(archive,delivery,prefix+"transport.json");
    checks = read_json(statsFile);
    trans = read_json(transportFile);
    assert(checks.seed==seed && checks.n_packets==cfg.parents_per_seed && ...
        trans.summary.group_index_reference==p.group_index && ...
        trans.summary.a_total_m_inv==cfg.absorption_m_inv && trans.summary.b_m_inv==cfg.scattering_m_inv, ...
        '归档种子、光子数或水体参数不一致。');
    versions(s,:) = {struct('file',prefix+"terminal_histories.npz",'sha256',nh), ...
        struct('file',prefix+"run_statistics.json",'sha256',sh), ...
        struct('file',prefix+"transport.json",'sha256',th)};
    x = read_arrays(file,fields,cfg.parents_per_seed);

    front = x.exit_status==1;
    accepted = front & x.final_direction(:,3)>=cosd(p.fov_half_angle_deg);
    radius2 = sum(x.final_position_m(:,1:2).^2,2);
    n = cfg.parents_per_seed;
    modelTime = x.path_length_m*(p.group_index/cfg.c0_m_s);
    assert(max(abs(x.arrival_time_s-modelTime))<1e-19, '归档到达时间与光程不一致。');
    delay = (x.path_length_m-p.distance_m)*(p.group_index/cfg.c0_m_s);
    assert(all(delay(accepted)>-1e-20),'前向光路的时延早于轴向参考。');
    delay = max(delay,0);
    assert(all(isfinite(x.remaining_weight) & x.remaining_weight>=0 & x.remaining_weight<=1) && ...
        max(abs(x.remaining_weight-exp(-cfg.absorption_m_inv*x.path_length_m)))<1e-12, ...
        '归档权重未通过一次吸收检查。');

    for a = 1:numel(cfg.radii_m)
        keep = accepted & radius2<=cfg.radii_m(a)^2;
        q = struct('seed',seed,'radius_m',cfg.radii_m(a),'delay_s',delay(keep), ...
            'gain',x.remaining_weight(keep)/n,'scattered',x.scatter_count(keep)>0);
        computed = p.input_power_w*[sum(q.gain),sum(q.gain(~q.scattered)),sum(q.gain(q.scattered))];
        kinds = ["total","ballistic","scattered"];
        archived = zeros(size(kinds));
        hits = zeros(size(kinds));
        for z = 1:numel(kinds)
            name = labels(a)+"_"+kinds(z);
            archived(z) = checks.(matlab.lang.makeValidName(name+"_w"));
            hits(z) = checks.(matlab.lang.makeValidName(name+"_hits"));
        end
        residual = max(abs(computed-archived));
        assert(residual<=1e-15 && isequal(hits,[numel(q.gain),nnz(~q.scattered),nnz(q.scattered)]), ...
            '孔径 %.3g mm 种子 %d 功率或光子命中数与 6C 归档不一致。',q.radius_m*1e3,seed);
        t = delay_stats(seed,q.radius_m,q.delay_s,q.gain,q.scattered,p,cfg);
        t.archived_total_w = archived(1);
        t.archived_ballistic_w = archived(2);
        t.archived_scatter_w = archived(3);
        t.max_abs_power_residual_w = residual;
        records{s,a} = q;
        rows{s,a} = t;
    end
    fprintf('Verified 6C seed %d.\n',seed);
end
stats = vertcat(rows{:});
end

function [pool,bins,curves] = describe_cir(records,p,cfg)
groups = cell(1,numel(cfg.radii_m));
histograms = cell(size(groups));
curves = cell(size(groups));
edges = cfg.bin_edges_ps;
for a = 1:numel(groups)
    rec = vertcat(records{:,a});
    tau = vertcat(rec.delay_s);
    gain = vertcat(rec.gain)/numel(cfg.seeds);
    sc = vertcat(rec.scattered);
    groups{a} = delay_stats(0,cfg.radii_m(a),tau,gain,sc,p,cfg);
    idx = discretize(tau*1e12,edges);
    assert(all(isfinite(idx)),'CIR 时延分箱丢失样本。');
    n = numel(edges)-1;
    b = accumarray(idx,gain.*~sc,[n 1],@sum,0);
    h = accumarray(idx,gain.*sc,[n 1],@sum,0);
    assert(abs(sum(b+h)-sum(gain))<1e-14,'CIR 分箱未保持功率增益。');
    histograms{a} = table(repmat(cfg.radii_m(a),n,1),edges(1:end-1).',edges(2:end).', ...
        b,h,b+h,'VariableNames',{'radius_m','delay_bin_left_ps','delay_bin_right_ps', ...
        'ballistic_gain','scattered_gain','total_gain'});
    tps = logspace(-3,3,151);
    curve = arrayfun(@(cut) sum(gain(tau>=cut*1e-12 & sc))/sum(gain),tps);
    curves{a} = struct('delay_ps',tps,'fraction',curve);
end
pool = vertcat(groups{:});
bins = vertcat(histograms{:});
end

function t = delay_stats(seed,radius,tau,gain,sc,p,c)
dc = sum(gain);
scGain = sum(gain(sc));
assert(dc>0 && scGain>0,'到达样本需要非零光功率。');
mu = sum(gain.*tau)/dc;
rmsDelay = sqrt(sum(gain.*(tau-mu).^2)/dc);
[sorted,idx] = sort(tau(sc));
scatterWeights = gain(sc);
cdf = cumsum(scatterWeights(idx))/scGain;
scatterP95 = sorted(find(cdf>=.95,1));
scatterP50 = sorted(find(cdf>=.50,1));
t = table(seed,radius,nnz(~sc),nnz(sc),p.input_power_w*dc,p.input_power_w*sum(gain(~sc)), ...
    p.input_power_w*scGain,scGain/dc,mu*1e12,rmsDelay*1e12,scatterP50*1e12, ...
    scatterP95*1e12,max(tau)*1e12,'VariableNames',{'seed','radius_m','ballistic_hits','scattered_hits', ...
    'total_power_w','ballistic_power_w','scattered_power_w','scattered_fraction','mean_delay_ps', ...
    'rms_delay_ps','scatter_median_delay_ps','scatter_p95_delay_ps','max_sample_delay_ps'});
for k = 1:numel(c.diagnostic_tails_ps)
    threshold = c.diagnostic_tails_ps(k);
    hit = sc & tau>=threshold*1e-12;
    t.("scatter_tail_hits_ge_"+threshold+"ps") = nnz(hit);
    t.("received_fraction_ge_"+threshold+"ps") = sum(gain(hit))/dc;
end
end

function test = check_fractional_taps()
h1 = nrz_taps([0;.25],[.4;.6],1);
h2 = nrz_taps(1.25,1,1);
assert(max(abs(h1-[.85;.15]))<1e-14 && isequal(h2,[0;.75;.25]),'分数时延解析回归失败。');
assert(abs(nrz_taps(0,0.25,1)-.25)<1e-14,'零延迟回退到单径失败。');
test = struct('mixed_gain',h1,'one_symbol_plus_fraction',h2,'zero_delay_passed',true);
end

function h = nrz_taps(delay,gain,period)
% 自然矩形 NRZ 与积分判决在比特边界精确分配每条光路的重叠占比。
d = delay/period;
k = floor(d);
f = d-k;
h = accumarray([k+1;k+2],[gain.*(1-f);gain.*f],[],@sum,0);
h = h(1:find(h>0,1,'last'));
end

function [bySeed,summary] = compare_ook(records,p,c)
rows = cell(numel(records),numel(c.rates_bps));
sigma = c.detector.sigma_a;
scale = p.input_power_w*c.detector.responsivity_a_w*c.detector.coupling;
n = c.data_bits_per_seed;
for s = 1:numel(c.seeds)
    stream = RandStream('mt19937ar','Seed',c.bit_noise_seed_base+c.seeds(s));
    bits = rand(stream,n+1,1)<.5;
    payload = bits(2:end);
    noise = sigma*randn(stream,n,1);
    for a = 1:numel(c.radii_m)
        q = records{s,a};
        dc = sum(q.gain);
        midpoint = scale*dc/2;
        pure = scale*dc*double(payload)+noise;
        wrongSingle = (pure>=midpoint)~=payload;
        pSingle = .5*erfc(midpoint/(sqrt(2)*sigma));
        for j = 1:numel(c.rates_bps)
            rate = c.rates_bps(j);
            h = nrz_taps(q.delay_s,q.gain,1/rate);
            assert(numel(h)<=2,'当前精确 BER 检查使用至多一个前导比特。');
            late = sum(h(2:end));
            delayed = scale*(h(1)*double(payload)+late*double(bits(1:end-1)))+noise;
            wrongDelayed = (delayed>=midpoint)~=payload;
            % 等概独立 OOK 的四种相邻比特组合得到精确条件概率的平均。
            margin = scale*[h(1),h(1)+late,0,late]-midpoint;
            pMulti = mean(.5*erfc(margin.*[1 1 -1 -1]/(sqrt(2)*sigma)));
            flip = nnz(xor(wrongDelayed,wrongSingle));
            diffMC = (nnz(wrongDelayed)-nnz(wrongSingle))/n;
            pairMCSE = sqrt(max(0,flip/n-diffMC^2)/n);
            % 共享噪声后，1 Mb/s 的稀有配对判决变化可为零。保留解析变化。
            assert(abs(diffMC-(pMulti-pSingle))<=6*pairMCSE+8/n, ...
                '同功率 OOK 判决结果超出配对验证容差。');
            g = sub2ind(size(records),s,a);
            rows{g,j} = table(q.seed,q.radius_m,rate,n,nnz(wrongSingle),nnz(wrongDelayed), ...
                flip,pSingle,pMulti,pMulti-pSingle,diffMC,pairMCSE,dc,late/dc,sum(h)-dc, ...
                'VariableNames',{'seed','radius_m','bit_rate_bps','payload_bits','single_errors','multipath_errors', ...
                'different_decisions','single_analytic_ber','multipath_analytic_ber','analytic_delta_ber', ...
                'paired_mc_delta_ber','paired_mc_standard_error','dc_gain','previous_bits_gain_fraction','gain_closure_error'});
        end
    end
end
bySeed = sortrows(vertcat(rows{:}),{'radius_m','bit_rate_bps','seed'});
[id,summary] = findgroups(bySeed(:,{'radius_m','bit_rate_bps'}));
summary.mc_seed_count = splitapply(@numel,bySeed.seed,id);
summary.payload_bits = splitapply(@sum,bySeed.payload_bits,id);
summary.single_errors = splitapply(@sum,bySeed.single_errors,id);
summary.multipath_errors = splitapply(@sum,bySeed.multipath_errors,id);
summary.different_decisions = splitapply(@sum,bySeed.different_decisions,id);
summary.single_mc_ber = summary.single_errors./summary.payload_bits;
summary.multipath_mc_ber = summary.multipath_errors./summary.payload_bits;
summary.single_analytic_ber = splitapply(@mean,bySeed.single_analytic_ber,id);
summary.multipath_analytic_ber = splitapply(@mean,bySeed.multipath_analytic_ber,id);
summary.analytic_delta_ber = splitapply(@mean,bySeed.analytic_delta_ber,id);
d = 2.7764451051978*splitapply(@std,bySeed.analytic_delta_ber,id)./sqrt(summary.mc_seed_count);
summary.analytic_ci95_lo = summary.analytic_delta_ber-d;
summary.analytic_ci95_hi = summary.analytic_delta_ber+d;
summary.max_previous_bits_gain_fraction = splitapply(@max,bySeed.previous_bits_gain_fraction,id);
end

function a = read_arrays(archive,fields,n)
folder = tempname;
mkdir(folder);
paths = fullfile(folder,string(fields)+".npy");
cleaner = onCleanup(@() remove_temp(paths,folder)); %#ok<NASGU>
zip = java.util.zip.ZipFile(char(archive));
zipCloser = onCleanup(@() zip.close()); %#ok<NASGU>
for k = 1:numel(fields)
    entry = zip.getEntry(char(string(fields{k})+".npy"));
    assert(~isempty(entry) && entry.getSize()<n*24+65536,'NPZ 字段缺失或超出预期。');
    input = zip.getInputStream(entry);
    streamCloser = onCleanup(@() input.close());
    target = java.io.File(char(paths(k)));
    java.nio.file.Files.copy(input,target.toPath(),javaArray('java.nio.file.CopyOption',0));
    clear streamCloser
    a.(fields{k}) = read_npy(paths(k),n);
end
end

function a = read_npy(file,n)
% 本入口只读归档内固定的二维 C 顺序或一维数值数组。
id = fopen(file,'rb','ieee-le');
assert(id>=0,'无法打开 NPZ 数组。');
closer = onCleanup(@() fclose(id)); %#ok<NASGU>
assert(isequal(fread(id,8,'*uint8')',uint8([147 double('NUMPY') 1 0])), ...
    '只支持当前归档的 NPY 1.0 格式。');
len = fread(id,1,'uint16');
header = char(fread(id,len,'*uint8')');
dtype = regexp(header,"'descr'\s*:\s*'([^']+)'",'tokens','once');
shape = regexp(header,"'shape'\s*:\s*\(([0-9 ,]+)\)",'tokens','once');
assert(~isempty(dtype) && ~isempty(shape) && contains(header,"'fortran_order': False"),'归档数组头格式改变。');
dims = str2double(regexp(shape{1},'\d+','match'));
assert(dims(1)==n && (isscalar(dims) || isequal(dims,[n 3])),'不支持当前归档数组的形状。');
kinds = {'<f8','<i4','|i1'};
formats = {'double','int32','int8'};
k = find(strcmp(kinds,dtype{1}));
assert(isscalar(k),'不支持归档数组的数据类型。');
a = fread(id,prod(dims),formats{k});
assert(numel(a)==prod(dims) && isempty(fread(id,1,'*uint8')),'NPY 实际数据长度不符。');
if numel(dims)==2
    a = reshape(a,dims(2),dims(1)).';
end
end

function remove_temp(paths,folder)
for path = paths
    if isfile(path)
        delete(path);
    end
end
rmdir(folder);
end

function [fingerprint,file] = verify_input(root,delivery,relative)
file = fullfile(root,relative);
entry = delivery.files(strcmp(string({delivery.files.path}),relative));
info = dir(file);
assert(isscalar(entry) && isscalar(info) && info.bytes==entry.bytes,'归档清单缺失或大小不符 %s。',file);
fingerprint = sha256(file);
assert(strcmp(fingerprint,entry.sha256),'归档 SHA256 不匹配 %s。',file);
end

function j = read_json(file)
j = jsondecode(fileread(file,Encoding="UTF-8"));
end

function hex = sha256(file)
id = fopen(file,'rb');
assert(id>=0,'无法读取 %s。',file);
closer = onCleanup(@() fclose(id)); %#ok<NASGU>
d = java.security.MessageDigest.getInstance('SHA-256');
while ~feof(id)
    bytes = fread(id,2^20,'*int8');
    if ~isempty(bytes)
        d.update(bytes);
    end
end
hex = lower(reshape(dec2hex(typecast(d.digest(),'uint8'),2).',1,[]));
end

function plots(folder,bins,curves,ook,c)
fig = figure('Visible','off','Color','white','Position',[80 80 1180 730]);
closer = onCleanup(@() close(fig)); %#ok<NASGU>
font = 'Microsoft YaHei';
direct = [0.16 .37 .64];
scat = [.78 .36 .17];
layout = tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
for a = 1:numel(c.radii_m)
    ax = nexttile(layout,a);
    t = bins(bins.radius_m==c.radii_m(a),:);
    middle = sqrt(t.delay_bin_left_ps.*t.delay_bin_right_ps);
    middle(1) = 0.0007;
    b = t.ballistic_gain>0 & isfinite(middle);
    s = t.scattered_gain>0 & isfinite(middle);
    loglog(ax,middle(b),t.ballistic_gain(b),'o','MarkerFaceColor',direct,'Color',direct,'DisplayName','弹道光');
    hold(ax,'on');
    loglog(ax,middle(s),t.scattered_gain(s),'.','MarkerSize',13,'Color',scat,'DisplayName','散射光');
    title(ax,sprintf('接收半径 %g mm',c.radii_m(a)*1e3),'FontName',font);
    ylabel(ax,'每个时延箱的功率增益');
    xlabel(ax,'相对轴向的时延 (ps)');
    ax.FontName = font;
    xlim(ax,[5e-4 1e3]);
    grid(ax,'on');
    legend(ax,'Location','best','FontName',font);

    ax = nexttile(layout,a+2);
    d = curves{a};
    visible = d.fraction>0;
    loglog(ax,d.delay_ps(visible),100*d.fraction(visible),'LineWidth',1.65,'Color',scat);
    grid(ax,'on');
    xlim(ax,[1e-3 1e3]);
    ax.FontName = font;
    xlabel(ax,'尾部起始时延 (ps)');
    ylabel(ax,'剩余散射功率 / 总接收功率 (%)');
end
title(layout,'5 m 无湍流 · 6C 五个普通 MC 种子的双孔径冲激响应','FontName',font);
exportgraphics(fig,fullfile(folder,'双孔径CIR与散射尾部.png'),'Resolution',165);
clf(fig);
fig.Position(4)=460;
layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
for a = 1:numel(c.radii_m)
    ax = nexttile(layout);
    t = ook(ook.radius_m==c.radii_m(a),:);
    loglog(ax,t.bit_rate_bps/1e6,t.analytic_delta_ber,'o-','Color',direct, ...
        'MarkerFaceColor',direct,'LineWidth',1.6);
    ax.FontName = font;
    grid(ax,'on');
    ax.XMinorGrid = 'off';
    ax.YMinorGrid = 'off';
    xlim(ax,[.70 1400]);
    ylim(ax,[min(t.analytic_delta_ber)*.55 max(t.analytic_delta_ber)*1.65]);
    xlabel(ax,'设定比特率 (Mb/s)');
    ylabel(ax,'多径 − 同功率单径的 BER');
    title(ax,sprintf('接收半径 %g mm',c.radii_m(a)*1e3));
end
title(layout,'理想 NRZ 判决的多径附加误码率 · 接收功率与噪声一致','FontName',font);
exportgraphics(fig,fullfile(folder,'同功率单径与多径BER.png'),'Resolution',165);
end

function write_report(folder,p,c,bySeed,pool,ook)
id = fopen(fullfile(folder,'5m静态CIR与OOK报告.md'),'w','n','UTF-8');
assert(id>=0,'无法写入 CIR 中文报告。');
closer = onCleanup(@() fclose(id)); %#ok<NASGU>
fprintf(id,['# 5 m 静态信道冲激响应与 OOK\n\n' ...
    '本次直接读取 6C 无湍流的普通蒙特卡洛逐光子终态。五个独立散射种子各发射 %d 个父光子包。' ...
    '采用 532 nm、5 m、1 mW、60° 接收半视场角及两个居中的固定圆孔。' ...
    '路径时延按 Δτ = n_g(L_path − 5 m)/c₀ 计算，群折射率沿用归档值 %.3f。' ...
    '分量使用已包含路径吸收的权重，按散射次数区分弹道和散射。双孔径功率及命中数均与归档复核，' ...
    '最大功率差为 %.3g W。\n\n' ...
    '| 孔径半径 (mm) | 平均接收功率 (µW) | 散射占比 | 散射命中数 | 散射加权中位时延 (ps) | 全功率 RMS 时延 (ps) | 最晚样本 (ps) |\n' ...
    '| ---: | ---: | ---: | ---: | ---: | ---: | ---: |\n'], ...
    c.parents_per_seed,p.group_index,max(bySeed.max_abs_power_residual_w));
for a = 1:height(pool)
    t = pool(a,:);
    fprintf(id,'| %.3g | %.6f | %.4f%% | %d | %.6g | %.6g | %.6g |\n',t.radius_m*1e3, ...
        t.total_power_w*1e6,t.scattered_fraction*100,t.scattered_hits,t.scatter_median_delay_ps, ...
        t.rms_delay_ps,t.max_sample_delay_ps);
end
fprintf(id,['\n每个孔径的尾部功率分母为本孔径总接收功率。尾部统计保留各种子命中数和功率。' ...
    '稀有晚到光路会显著影响 RMS 时延，报告的最晚时延是归档中的最大样本。']);
for a = 1:height(pool)
    data = bySeed(bySeed.radius_m==pool.radius_m(a),:);
    fprintf(id,' %.3g mm 孔径各独立种子的 RMS 时延范围为 %.4g–%.4g ps。',pool.radius_m(a)*1e3, ...
        min(data.rms_delay_ps),max(data.rms_delay_ps));
end
fprintf(id,['\n\n## 保持总功率相同的 OOK 对照\n\n' ...
    '每条原始光路按连续时延与 NRZ 符号窗的实际重叠积分，延迟分量可以跨到下一比特。' ...
    '单径使用相同的总功率增益，两组共用比特、噪声和判决中点。每种子判决 %d 个数据比特。' ...
    '判决点噪声 RMS 为 2 µA，响应度 0.30 A/W，耦合效率 0.80。' ...
    '采用已知定时及理想矩形脉冲，BER 解析差对四种等概的相邻比特组合求平均。' ...
    '统计表同时保留随机回放的实际误码数，解析值可量化小于单次随机统计分辨率的影响。\n\n' ...
    '| 半径 (mm) | 设定速率 (Mb/s) | 单径解析 BER | 多径解析 BER 增量 | 单径 / 多径误码数 |\n' ...
    '| ---: | ---: | ---: | ---: | ---: |\n'],c.data_bits_per_seed);
for i = 1:height(ook)
    t = ook(i,:);
    fprintf(id,'| %.3g | %.4g | %.8g | %.6g | %d / %d |\n',t.radius_m*1e3,t.bit_rate_bps/1e6, ...
        t.single_analytic_ber,t.analytic_delta_ber,t.single_errors,t.multipath_errors);
end
fprintf(id,['\n结果适用于给定静态水体、粒径、接收条件和噪声模型。' ...
    '高码率档用于检视多径时延的灵敏度。实际可用码率、动态散射和实际接收机响应需要进一步标定。\n\n' ...
    '- [双孔径 CIR 与散射尾部](双孔径CIR与散射尾部.png)\n' ...
    '- [同功率单径与多径 BER](同功率单径与多径BER.png)\n' ...
    '- [各蒙特卡洛种子的 CIR 与归档功率复核](各种子CIR及功率复核.csv)\n' ...
    '- [尾部统计](双孔径散射尾部.csv)\n' ...
    '- [同功率 OOK 对照](同功率OOK对照.csv)\n' ...
    '- [运行协议与 SHA256](运行协议.json)\n']);
end

