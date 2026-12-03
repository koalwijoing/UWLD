function frame_check(root,outdir)
% 逐帧调制编码回放（uwld_replay_modem）的核对，结果写到 outdir/frame_check.mat。
% A 单帧、恒定信道时与静态调制页 uwld_modem_replay 逐位相同（9 种调制 × 4 种编码 × 3 种噪声，
%   另加高速率多抽头信道）；B 逐帧衰落下未编码 OOK 的逐帧误码与解析值 Q(I1/2σ) 一致，
%   并与原有未编码 OOK 回放接近；C 各方式共用随机数、某帧结果与其他帧是否参与无关；
%   D 码块长于一帧、块数超限、尺寸不符时报错；E 回放通道拆分与静态 CIR 来源一致；F 用时。
if nargin<1, root = 'E:/UWLD'; end
if nargin<2, outdir = fileparts(mfilename('fullpath')); end
addpath(root,'-begin');
assert(strcmpi(strrep(fileparts(which('uwld_replay_modem')),'\','/'),strrep(root,'\','/')));
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
fecs = ["None","RS","Turbo","LDPC"];
seed = 671281;
fails = 0;

%% 案例：界面默认 5 m（颗粒散射、湍流），缩小网格与 MC 以便快速运行
p = uwld_defaults();
p.grid = 96; p.frames = 8; p.layers = 20; p.packets = 2048; p.directions = 8;
tic; r = uwld_run(p);
if iscell(r), r = r{1}; end
fprintf('CASE 5 m grid %d frames %d radii %s run %.1f s\n',p.grid,p.frames,mat2str(r.aperture_radii_m),toc);
assert(isfield(r.scattering,'arrivals'));

%% A 与静态调制页逐位相同
rowsA = {};
noises = struct('label',{'equivalent 3.3 uA','equivalent 6 uA','physical'}, ...
    'model',{'equivalent','equivalent','physical'},'sigma',{3.3e-6,6e-6,2e-6}, ...
    'thermal',{1e-10,1e-10,4.2e-9});
for ap = 1:numel(r.aperture_radii_m)
    arrivals = vertcat(r.scattering.arrivals{:,ap});
    profile = struct('delay_s',vertcat(arrivals.excess_delay_s), ...
        'power_w',vertcat(arrivals.power_w)/numel(arrivals));
    b = r.analytic_ballistic_w(ap);
    s = sum(profile.power_w);
    for q = 1:numel(noises)
        rr = r;
        rr.parameters.noise_model = noises(q).model;
        rr.parameters.decision_noise_rms_a = noises(q).sigma;
        rr.parameters.thermal_density_a_sqrt_hz = noises(q).thermal;
        if ap==2 && q==3, continue; end
        cases = [repmat({2e6},1,1)];
        for net = [cases{:}]
            for mode = modes
                for fec = fecs
                    rowsA(end+1,:) = compare_static(rr,ap,mode,fec,net,2,b,s,profile, ...
                        sprintf('ap%d %s',ap,noises(q).label)); %#ok<AGROW>
                end
            end
        end
    end
end
% 高速率：采样周期短到散射时延分到多个抽头
rr = r;
rr.parameters.decision_noise_rms_a = 3.3e-6;
arrivals = vertcat(r.scattering.arrivals{:,1});
profile = struct('delay_s',vertcat(arrivals.excess_delay_s),'power_w',vertcat(arrivals.power_w)/numel(arrivals));
for pair = {["OOK","None"],["4-PAM","Turbo"],["16-PPM","LDPC"],["DCO-OFDM","None"],["8-PPM","RS"]}
    for net = [2e8 2e9]
        rowsA(end+1,:) = compare_static(rr,1,pair{1}(1),pair{1}(2),net,2, ...
            r.analytic_ballistic_w(1),sum(profile.power_w),profile,'ap1 high rate'); %#ok<AGROW>
    end
end
A = cell2table(rowsA,'VariableNames',{'label','mode','fec','net_bps','taps','static','frame','same'});
% 合成的长时延散射：每个 MC 种子 400 个到达，时延 0–40 ns，总量约为弹道光的 30%，用于多抽头信道
rs = r;
stream = RandStream('mrg32k3a','Seed',5);
for k = 1:size(rs.scattering.arrivals,1)
    rs.scattering.arrivals{k,1} = struct('excess_delay_s',40e-9*rand(stream,400,1).^2, ...
        'power_w',0.6*r.analytic_ballistic_w(1)*rand(stream,400,1)/400);
end
rs.parameters.decision_noise_rms_a = 3.3e-6;
arrivals = vertcat(rs.scattering.arrivals{:,1});
profile = struct('delay_s',vertcat(arrivals.excess_delay_s),'power_w',vertcat(arrivals.power_w)/numel(arrivals));
rowsS = {};
for net = [1e7 1e8]
    for mode = modes
        rowsS(end+1,:) = compare_static(rs,1,mode,"None",net,2,rs.analytic_ballistic_w(1), ...
            sum(profile.power_w),profile,'synthetic 40 ns'); %#ok<AGROW>
    end
    for pair = {["4-PAM","RS"],["8-PPM","Turbo"],["OOK","LDPC"]}
        rowsS(end+1,:) = compare_static(rs,1,pair{1}(1),pair{1}(2),net,2,rs.analytic_ballistic_w(1), ...
            sum(profile.power_w),profile,'synthetic 40 ns'); %#ok<AGROW>
    end
end
S = cell2table(rowsS,'VariableNames',A.Properties.VariableNames);
fprintf('A2 synthetic multi-tap channel: %d/%d identical, taps %d-%d, static errors in %d\n', ...
    nnz(S.same),height(S),min(S.taps),max(S.taps),nnz(isnan(S.static(:,1))));
A = [A;S];
fprintf('A %d/%d combinations identical to uwld_modem_replay\n',nnz(A.same),height(A));
fails = fails + nnz(~A.same);
fprintf('A errors>0 in %d combinations (decoded bit errors>0 in %d)\n', ...
    nnz(A.static(:,1)>0),nnz(A.static(:,2)>0));
fprintf('A max taps %d\n',max(A.taps));

%% B 逐帧衰落：未编码 OOK 与解析值
session = uwld_receiver_session(r,1,"medium",IncludeProtected=true);
ch = uwld_replay_channel(r,1,session);
rec = session.ook.config;
rec.decision_noise_rms_a = 6e-6;
capacity = floor(rec.bit_rate/session.fps/1024);
rowsB = {};
for a = 1:numel(session.radii_m)
    o = uwld_replay_modem(ch.ballistic_w(:,:,a),ch.scatter_w(:,:,a),session.frame0,seed, ...
        session.included,session.fps,session.input_w,rec,"OOK","None",rec.bit_rate,capacity, ...
        ScatterDelay=ch.delay{a});
    legacy = uwld_replay_ook(session.power_w(:,:,a),session.frame0,session.seed,session.included, ...
        session.fps,session.input_w,rec);
    on = rec.responsivity_a_w*rec.coupling*session.power_w(:,:,a);
    pe = 0.5*erfc(on/(2*rec.decision_noise_rms_a)/sqrt(2));
    nbits = capacity*1024;
    for m = 1:numel(session.methods)
        use = session.included;
        expected = sum(nbits*pe(use,m));
        sd = sqrt(sum(nbits*pe(use,m).*(1-pe(use,m))));
        observed = sum(o.bit_errors(use,m));
        z = (observed-expected)/sd;
        frameZ = (o.bit_errors(use,m)-nbits*pe(use,m))./sqrt(nbits*pe(use,m).*(1-pe(use,m)));
        rowsB(end+1,:) = {session.radii_m(a),session.methods(m),nnz(use),observed,expected,z, ...
            max(abs(frameZ)),o.ber(m),legacy.total_ber(m,1)}; %#ok<AGROW>
    end
end
B = cell2table(rowsB,'VariableNames',{'radius_m','method','frames','observed','expected','z', ...
    'max_frame_z','ber','legacy_ber'});
disp(B);
okB = all(abs(B.z)<4) && all(B.max_frame_z<5);
fprintf('B %s: |z| max %.2f, per-frame |z| max %.2f, BER / legacy pilot replay %.3f-%.3f\n', ...
    pass(okB),max(abs(B.z)),max(B.max_frame_z),min(B.ber./B.legacy_ber),max(B.ber./B.legacy_ber));
fails = fails + ~okB;

%% C 共用随机数与帧子集
rec.decision_noise_rms_a = 4e-6;
twin = cat(2,ch.ballistic_w(:,1,1),ch.ballistic_w(:,1,1));
twinS = cat(2,ch.scatter_w(:,1,1),ch.scatter_w(:,1,1));
o2 = uwld_replay_modem(twin,twinS,session.frame0,seed,session.included,session.fps, ...
    session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
okC1 = isequaln(o2.bit_errors(:,1),o2.bit_errors(:,2)) && isequaln(o2.coded_errors(:,1),o2.coded_errors(:,2));
full = uwld_replay_modem(ch.ballistic_w(:,:,1),ch.scatter_w(:,:,1),session.frame0,seed,session.included, ...
    session.fps,session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
subset = session.included;
subset(find(subset,2)) = false;          % 去掉最早两个有效帧
part = uwld_replay_modem(ch.ballistic_w(:,:,1),ch.scatter_w(:,:,1),session.frame0,seed,subset, ...
    session.fps,session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
okC2 = isequaln(part.coded_errors(subset,:),full.coded_errors(subset,:)) && ...
    isequaln(part.bit_errors(subset,:),full.bit_errors(subset,:));
mirror = uwld_replay_modem(ch.ballistic_w(:,1,1),ch.scatter_w(:,1,1),session.frame0,seed, ...
    session.included,session.fps,session.input_w,rec,"4-PPM","RS",1e6,4,ScatterDelay=ch.delay{1});
okC3 = isequaln(mirror.coded_errors(:,1),full.coded_errors(:,1)) && ...
    isequaln(mirror.bit_errors(:,1),full.bit_errors(:,1));
fprintf('C %s: identical columns %d, frame subset %d, single-method call equals its column %d\n', ...
    pass(okC1&&okC2&&okC3),okC1,okC2,okC3);
fprintf('C coded errors per frame (fixed): %s\n',mat2str(full.coded_errors(session.included,1).'));
fails = fails + ~(okC1&&okC2&&okC3);

%% D 报错
okD = expect_error(@() uwld_replay_modem(1e-5,0,1,seed,true,25,1e-3,rec,"OOK","LDPC",5e5,1), ...
    'UWLD:ModemBlockTooLong');
okD(2) = expect_error(@() uwld_replay_modem(1e-5,0,1,seed,true,25,1e-3,rec,"OOK","LDPC",1e6,2), ...
    'UWLD:ModemBlocks');
okD(3) = expect_error(@() uwld_replay_modem(ones(3,1)*1e-5,zeros(2,1),[1;2;3],seed,true(3,1),25, ...
    1e-3,rec,"OOK","None",1e6,1),'UWLD:ModemReplayInput');
okD(4) = expect_error(@() uwld_replay_modem(1e-5,0,1,seed,false,25,1e-3,rec,"OOK","None",1e6,1), ...
    'UWLD:ModemReplayInput');
fprintf('D %s: %s\n',pass(all(okD)),mat2str(okD));
fails = fails + ~all(okD);

%% E 通道拆分与静态 CIR 来源
okE = true;
for a = 1:numel(session.radii_m)
    arrivals = vertcat(r.scattering.arrivals{:,a});
    ref = struct('delay_s',vertcat(arrivals.excess_delay_s),'power_w',vertcat(arrivals.power_w)/numel(arrivals));
    fprintf('E aperture %g mm: %d scattered arrivals\n',1e3*session.radii_m(a),numel(ref.delay_s));
    if isempty(ref.delay_s) || ~(sum(ref.power_w)>0)
        okE = okE && isempty(ch.delay{a});
    else
        okE = okE && isequal(ch.delay{a},ref);
    end
end
okE = okE && isequaln(ch.ballistic_w+ch.scatter_w,session.power_w) && ...
    isequaln(ch.protected_ballistic_w+ch.protected_scatter_w,session.protected.power_w);
q = uwld_defaults();
q.grid = 96; q.frames = 4; q.layers = 20; q.mie = false;
flat = uwld_run(q);
if iscell(flat), flat = flat{1}; end
fs = uwld_receiver_session(flat,1,"medium",IncludeProtected=true);
fch = uwld_replay_channel(flat,1,fs);
okE = okE && all(cellfun(@isempty,fch.delay));
fprintf('E %s: delay profiles equal static CIR source, parts sum to replay power, no-particle case flat\n',pass(okE));
fprintf('E scattered share of 1-level power (3 mm, fixed): %s\n', ...
    mat2str(round(ch.scatter_w(session.included,1,1)./session.power_w(session.included,1,1),4).'));
fails = fails + ~okE;

%% F 用时（界面默认：每帧 1 块，所选孔径的三种方法）
rec = session.ook.config;
rowsF = {};
for mode = ["OOK","16-PPM","DCO-OFDM-16QAM"]
    for fec = fecs
        t = tic;
        o = uwld_replay_modem(ch.ballistic_w(:,:,1),ch.scatter_w(:,:,1),session.frame0,seed, ...
            session.included,session.fps,session.input_w,rec,mode,fec,rec.bit_rate,1, ...
            ScatterDelay=ch.delay{1});
        el = toc(t);
        rowsF(end+1,:) = {mode,fec,nnz(session.included),el,el/(3*nnz(session.included)), ...
            o.ber(1),o.bler(1)}; %#ok<AGROW>
    end
end
Ft = cell2table(rowsF,'VariableNames',{'mode','fec','frames','seconds','seconds_per_block','ber_fixed','bler_fixed'});
disp(Ft);

save(fullfile(outdir,'frame_check.mat'),'A','B','Ft','-v7');
fprintf('FRAME_CHECK %s (%d failed groups)\n',pass(fails==0),fails);
end

function row = compare_static(rr,ap,mode,fec,net,N,b,s,profile,label)
seed = 671281;
format = uwld_modem_format(mode);
codec = uwld_modem_codec(fec);
line = net/codec.rate;
fps = min(25,line/(N*codec.n));
x = []; o = []; ex = ""; eo = "";
try
    x = uwld_modem_replay(rr,ap,mode,fec,net,N,seed);
catch err
    ex = string(err.identifier)+": "+string(err.message);
end
try
    o = uwld_replay_modem(b,s,0,seed,true,fps,rr.parameters.input_w,rr.parameters,mode,fec,net,N, ...
        ScatterDelay=profile);
catch err
    eo = string(err.identifier)+": "+string(err.message);
end
taps = NaN;
fsHz = line*format.samples_per_bit;
d = floor([0;profile.delay_s]*fsHz);
taps = max(d)+2;
if isempty(x) || isempty(o)
    same = isempty(x) && isempty(o) && ex==eo;
    stat = [NaN NaN NaN]; frm = stat;
    fprintf('A %s %s %s %.3g b/s: static error "%s" frame error "%s" -> %d\n',label,mode,fec,net,ex,eo,same);
else
    stat = [x.coded_errors x.bit_errors x.block_errors];
    frm = [o.total_coded_errors o.total_bit_errors o.total_block_errors];
    same = isequal(stat,frm) && x.tx_mean_w==o.tx_mean_w && x.tx_peak_w==o.tx_peak_w && ...
        x.clip_fraction==o.clip_fraction && isequal(x.receiver,o.receiver);
    if ~same
        fprintf('A MISMATCH %s %s %s: static %s frame %s\n',label,mode,fec,mat2str(stat),mat2str(frm));
    end
end
row = {string(label),mode,fec,net,taps,stat,frm,same};
end

function ok = expect_error(f,id)
ok = false;
try
    f();
catch err
    ok = strcmp(err.identifier,id);
    if ~ok, fprintf('D unexpected %s: %s\n',err.identifier,err.message); end
end
end

function s = pass(ok)
s = 'FAIL';
if ok, s = 'PASS'; end
end
