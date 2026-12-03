function link_check(root,base,outdir)
% 通信设置改动的核对。root：改后代码；base：改前代码（HEAD 4c274f7 加 CODEX 未提交的三份文件）。
% A 默认参数下改前改后逐位相同：光学仿真（新增 5 个参数字段除外）、未编码 OOK 回放、静态与逐帧
%   调制编码回放（9 种调制 × 4 种编码）；默认 OFDM 参数显式传入与不传相同。
% B 新参数生效：OFDM 点数、循环前缀、偏置改变波形与采样率；循环前缀不足报错；非法值报错。
% C uwld_link_settings：旧案例缺字段按 OOK、未编码读取；线路速率与采样率与回放一致。
% D 界面：通信页控件、OFDM 输入随调制变灰、读数随设置更新、collect 与默认值、回放两页取案例初值。
if nargin<1, root = 'E:/UWLD'; end
if nargin<2, base = 'C:/Users/qq226/AppData/Local/Temp/aud/link/base'; end
if nargin<3, outdir = fileparts(mfilename('fullpath')); end
fails = 0;
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];
fecs = ["None","RS","Turbo","LDPC"];

%% A1 光学仿真与 OOK：改前改后
quick = @(p) setfields(p,{'grid',96;'frames',6;'layers',20;'packets',2048;'directions',8});
old = run_in(base,@() quick_case(quick(uwld_defaults())));
new = run_in(root,@() quick_case(quick(uwld_defaults())));
added = ["modulation","fec","ofdm_fft","ofdm_cp","ofdm_bias_sigma"];
np = new.r.parameters;
okFields = all(isfield(np,added)) && np.modulation=="OOK" && np.fec=="None" && ...
    np.ofdm_fft==64 && np.ofdm_cp==16 && np.ofdm_bias_sigma==3;
trimmed = new.r; trimmed.parameters = rmfield_list(trimmed.parameters,added);
same = isequaln(strip(old.r),strip(trimmed));
okA1 = okFields && same && isequaln(old.ook,new.ook);
fprintf('A1 %s: optical run identical apart from %d new parameter fields %d; uncoded OOK replay identical %d\n', ...
    pass(okA1),numel(added),same,isequaln(old.ook,new.ook));
fails = fails + ~okA1;

%% A2 调制编码回放：改前改后逐位相同
rowsOk = 0; total = 0;
for mode = modes
    for fec = fecs
        a = run_in(base,@() modem_pair(old.r,mode,fec,[]));
        b = run_in(root,@() modem_pair(new.r,mode,fec,[]));
        c = run_in(root,@() modem_pair(new.r,mode,fec,struct('fft',64,'cp',16,'bias_sigma',3)));
        ok = isequaln(a.static,b.static) && isequaln(a.frame,b.frame) && ...
            isequaln(b.static,c.static) && isequaln(b.frame,c.frame);
        rowsOk = rowsOk + ok; total = total + 1;
        if ~ok, fprintf('A2 MISMATCH %s %s\n',mode,fec); end
    end
end
fprintf('A2 %s: static and per-frame modem replays identical before/after %d/%d; explicit default OFDM identical\n', ...
    pass(rowsOk==total),rowsOk,total);
fails = fails + (rowsOk~=total);

%% B 新 OFDM 参数生效
use(root);
rec = uwld_receiver_settings(struct());
s = RandStream('mrg32k3a','Seed',3);
bits = rand(s,6200,1) < 0.5;
fs = 1e6*uwld_modem_format("DCO-OFDM").samples_per_bit;
results = {};
okB = true;
for o = {struct('fft',64,'cp',16,'bias_sigma',3),struct('fft',256,'cp',32,'bias_sigma',3), ...
        struct('fft',64,'cp',16,'bias_sigma',1.5),struct('fft',64,'cp',4,'bias_sigma',4)}
    f = uwld_modem_format("DCO-OFDM",o{1});
    st = RandStream('mrg32k3a','Seed',4);
    [llr,info] = uwld_imdd_waveform(bits,"DCO-OFDM",fs,1e-6,rec,st,o{1});
    okB = okB && info.ofdm_fft==o{1}.fft && info.ofdm_cp==o{1}.cp && info.ofdm_bias_sigma==o{1}.bias_sigma;
    results(end+1,:) = {o{1}.fft,o{1}.cp,o{1}.bias_sigma,f.samples_per_bit,info.clip_fraction, ...
        nnz((llr<0)~=bits)}; %#ok<AGROW>
end
B = cell2table(results,'VariableNames',{'fft','cp','bias_sigma','samples_per_bit','clip_fraction','hard_errors'});
disp(B);
okB = okB && B.clip_fraction(3) > B.clip_fraction(1) && B.clip_fraction(4) < B.clip_fraction(1) && ...
    B.samples_per_bit(2) < B.samples_per_bit(1);
% 循环前缀不足：3 个抽头的信道，cp = 1 报错，cp = 2 可算
taps = [1e-6;2e-7;1e-7];
okB = okB && expect_error(@() uwld_imdd_waveform(bits,"DCO-OFDM",fs,taps,rec,RandStream('mrg32k3a'), ...
    struct('fft',64,'cp',1,'bias_sigma',3)),'UWLD:OFDMShortCP');
uwld_imdd_waveform(bits,"DCO-OFDM",fs,taps,rec,RandStream('mrg32k3a'),struct('fft',64,'cp',2,'bias_sigma',3));
bad = {struct('fft',100),struct('fft',8),struct('cp',-1),struct('cp',80),struct('bias_sigma',0.5),struct('bias_sigma',7)};
for k = 1:numel(bad)
    okB = okB && expect_error(@() uwld_modem_format("DCO-OFDM",bad{k}),'UWLD:OFDMParameters');
end
fprintf('B %s: OFDM parameters reach the waveform, short CP and invalid values rejected\n',pass(okB));
fails = fails + ~okB;

%% C uwld_link_settings
legacy = rmfield_list(uwld_defaults(),added);
s0 = uwld_link_settings(legacy);
okC = s0.modulation=="OOK" && s0.fec=="None" && isequal([s0.ofdm.fft s0.ofdm.cp s0.ofdm.bias_sigma],[64 16 3]);
x = uwld_modem_replay(new.r,1,"4-PPM","Turbo",new.r.parameters.bit_rate,1,671281);
q = new.r.parameters; q.modulation = '4-PPM'; q.fec = 'Turbo';
s1 = uwld_link_settings(q);
okC = okC && abs(s1.line_rate_bps-x.line_rate_bps)<1e-6 && abs(s1.sample_rate_hz-x.sample_rate_hz)<1e-3 && ...
    abs(s1.noise_bandwidth_ratio-x.noise_bandwidth_ratio)<1e-12;
okC = okC && expect_error(@() uwld_link_settings(setfield(legacy,'modulation','QPSK')),'UWLD:LinkSettings') && ...
    expect_error(@() uwld_link_settings(setfield(legacy,'fec','BCH')),'UWLD:LinkSettings') && ...
    expect_error(@() uwld_link_settings(setfield(legacy,'ofdm_cp',100)),'UWLD:OFDMParameters');
fprintf('C %s: legacy case reads as OOK/None/64/16/3; line %.4g Mb/s, sample %.4g MS/s, ratio %.4g match replay\n', ...
    pass(okC),s1.line_rate_bps/1e6,s1.sample_rate_hz/1e6,s1.noise_bandwidth_ratio);
fails = fails + ~okC;

%% D 界面
fig = uwld_app('off');
closer = onCleanup(@() delete(fig));
w = @(k) findall(fig,'Tag',['uwld_param_' k]);
readout = findall(fig,'Tag','uwld_link_readout');
comm = findall(fig,'Tag','uwld_setup_comm');
comm.Parent.SelectedTab = comm; drawnow;
states = @() string({w('ofdm_fft').Enable,w('ofdm_cp').Enable,w('ofdm_bias_sigma').Enable});
s0 = states(); r0 = readout.Text;
set_value(w('modulation'),'DCO-OFDM'); s1 = states(); r1 = readout.Text;
set_value(w('fec'),'LDPC'); set_value(w('bit_rate'),100); r2 = readout.Text;
set_value(w('ofdm_cp'),64); set_value(w('ofdm_fft'),32);
cpAfter = w('ofdm_cp').Value; cpLimit = w('ofdm_cp').Limits(2); r3 = readout.Text;
fprintf('D FFT 64 -> 32 with CP 64: CP clamped to %g, limit %g\n',cpAfter,cpLimit);
set_value(w('ofdm_fft'),64); set_value(w('ofdm_cp'),16);
fprintf('D readouts: default "%s" | OFDM "%s" | LDPC 100 Mb/s "%s" | FFT 32 "%s"\n',r0,r1,r2,r3);
okD = isequal(s0,["off" "off" "off"]) && isequal(s1,["on" "on" "on"]) && contains(r0,'线路速率 1 Mb/s') && ...
    contains(r2,'线路速率 200 Mb/s') && cpAfter==32 && cpLimit==32 && contains(r3,'线路速率');
exportapp(fig,fullfile(outdir,'通信与噪声_OFDM.png'));
set_value(w('modulation'),'OOK'); set_value(w('fec'),'None'); set_value(w('bit_rate'),1);
okD = okD && isequal(states(),["off" "off" "off"]);
exportapp(fig,fullfile(outdir,'通信与噪声_默认.png'));
% collect 与默认值一致
cfgDefault = probe(fig);
okD = okD && isequaln(cfgDefault,uwld_defaults());
fprintf('D collect() equals uwld_defaults() at start-up values: %d\n',isequaln(cfgDefault,uwld_defaults()));
% 回放两页取案例初值：设 8-PPM + RS 后快速仿真
set_value(w('modulation'),'8-PPM'); set_value(w('fec'),'RS');
for k = {'grid',96;'frames',4;'layers',20;'packets',2048;'directions',8}.'
    set_value(w(k{1}),k{2});
end
start = findall(fig,'Tag','uwld_start'); feval(start.ButtonPushedFcn,start,[]);
views = findall(fig,'Tag','uwld_result_views');
receiver = findall(fig,'Tag','uwld_result_receiver');
oldTab = views.SelectedTab; views.SelectedTab = receiver;
feval(views.SelectionChangedFcn,views,struct('NewValue',receiver,'OldValue',oldTab));
rm = findall(fig,'Tag','uwld_replay_modem_modulation'); rf = findall(fig,'Tag','uwld_replay_modem_fec');
nav = findall(fig,'Tag','uwld_nav_analysis'); feval(nav.ButtonPushedFcn,nav,[]);
panelTab = findall(fig,'Tag','uwld_modem_tab'); pages = panelTab.Parent; oldPage = pages.SelectedTab;
pages.SelectedTab = panelTab;
feval(pages.SelectionChangedFcn,pages,struct('NewValue',panelTab,'OldValue',oldPage));
pm = findall(fig,'Tag','uwld_modem_modulation'); pf = findall(fig,'Tag','uwld_modem_fec');
fprintf('D initial values: receiver replay %s/%s, research panel %s/%s\n',rm.Value,rf.Value,pm.Value,pf.Value);
okD = okD && strcmp(rm.Value,'8-PPM') && strcmp(rf.Value,'RS') && strcmp(pm.Value,'8-PPM') && strcmp(pf.Value,'RS');
fprintf('D %s\n',pass(okD));
fails = fails + ~okD;
fprintf('LINK_CHECK %s (%d failed groups)\n',pass(fails==0),fails);
end

function p = setfields(p,pairs)
for k = 1:size(pairs,1), p.(pairs{k,1}) = pairs{k,2}; end
end

function p = probe(fig)
% collect() 是 uwld_app 的嵌套函数，作为 get_config 传给研究工具面板，从批次按钮回调的工作区取出。
button = findall(fig,'Tag','uwld_batch_cases');
info = functions(button.ButtonPushedFcn);
p = info.workspace{1}.get_config();
end

function c = readout_ok_color(~)
c = uwld_ui_theme().mute;
end

function r = quick_case(p)
r = uwld_run(p);
if iscell(r), r = r{1}; end
s = uwld_receiver_session(r,1,"medium",IncludeProtected=true);
r = struct('r',r,'ook',struct('fixed',s.ook,'protected',s.protected.ook));
end

function x = modem_pair(r,mode,fec,ofdm)
if isempty(ofdm)
    st = uwld_modem_replay(r,1,mode,fec,2e6,2,671281);
else
    st = uwld_modem_replay(r,1,mode,fec,2e6,2,671281,Ofdm=ofdm);
end
st = rmfield_list(st,"baseband");
p = r.parameters; p.decision_noise_rms_a = 4e-6;
power = 2e-5*(1+0.2*sin((1:6).'));
args = {power,0.05*power,(0:5).',671281,true(6,1),25,p.input_w,p,mode,fec,2e6,1};
if isempty(ofdm)
    fr = uwld_replay_modem(args{:});
else
    fr = uwld_replay_modem(args{:},Ofdm=ofdm);
end
fr = rmfield_list(fr,"baseband");
x = struct('static',st,'frame',fr);
end

function out = run_in(folder,f)
use(folder);
out = f();
end

function use(folder)
restoredefaultpath;
addpath(folder,'-begin');
clear functions %#ok<CLFUNC>
assert(strcmpi(strrep(fileparts(which('uwld_run')),'\','/'),strrep(folder,'\','/')),'代码路径不对：%s',which('uwld_run'));
end

function p = uwld_defaults_from(folder)
use(folder);
p = uwld_defaults();
end

function r = strip(r)
% 运行耗时、源码指纹与缓存命中随运行变化，不参与比较。
r = rmfield_list(r,["execution","source_version"]);
if isfield(r,'cache'), r = rmfield(r,'cache'); end
end

function s = rmfield_list(s,names)
for n = names
    if isfield(s,n), s = rmfield(s,n); end
end
end

function p = collect_of(fig)
d = uwld_defaults();
p = d;
for k = string(fieldnames(d)).'
    w = findall(fig,'Tag',"uwld_param_"+k);
    if isempty(w), continue; end
    v = w.Value;
    if isnumeric(v) && isa(w,'matlab.ui.control.NumericEditField')
        scales = struct('wavelength_m',1e-9,'input_w',1e-3,'waist_m',1e-3,'source_x_m',1e-3,'source_y_m',1e-3, ...
            'tilt_x_rad',1e-3,'tilt_y_rad',1e-3,'diameter_m',1e-6,'bubble_diameter_m',1e-6,'vx_m_s',1e-3, ...
            'vy_m_s',1e-3,'main_radius_m',1e-3,'comparison_radius_m',1e-3,'bit_rate',1e6, ...
            'decision_noise_rms_a',1e-6,'noise_bandwidth_hz',1e6,'thermal_density_a_sqrt_hz',1e-12, ...
            'background_power_w',1e-6,'dark_current_a',1e-9,'window_m',1e-3);
        if isfield(scales,k), v = v*scales.(k); end
    end
    p.(k) = v;
end
end

function set_value(widget,value)
widget.Value = value;
if ~isempty(widget.ValueChangedFcn)
    feval(widget.ValueChangedFcn,widget,struct('Value',value,'PreviousValue',[]));
end
end

function ok = expect_error(f,id)
ok = false;
try
    f();
catch err
    ok = strcmp(err.identifier,id);
    if ~ok, fprintf('unexpected error %s: %s\n',err.identifier,err.message); end
end
end

function s = pass(ok)
s = 'FAIL';
if ok, s = 'PASS'; end
end
