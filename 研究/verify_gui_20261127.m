function verify_gui_20261127()
% Reproduce the scan, BER, aperture and calibration fixes without changing archives.
root = fileparts(fileparts(mfilename('fullpath')));
addpath(root,'-begin');

water = uwld_water_presets();
project = find([water.absorption]==0.05 & [water.scattering]==0.5,1);
opts = struct('P_tx_W',[0.1 0.001 0.01],'water_set',string(water(project).name));
a = uwld_scenario_scan(opts);
opts.sigma_n = 40e-6;
b = uwld_scenario_scan(opts);
assert(a.max_power_index==1 && a.max_power_W==0.1 && b.max_range_m(2)<a.max_range_m(2));
assert(max(abs(b.min_P_tx_W./a.min_P_tx_W-20),[],'all')<1e-12);
assert(isequal(a.P_rx_W,b.P_rx_W));
fprintf('SCAN noise 2 -> 40 uA, 3 mm range %.6g -> %.6g m\n',a.max_range_m(2),b.max_range_m(2));
cfg = opts;
cfg.w0_m = 2e-3;
w = uwld_scenario_scan(cfg);
assert(~isequal(w.P_rx_W,b.P_rx_W));
cfg = opts;
cfg.coupling = 0.5;
assert(~isequal(uwld_scenario_scan(cfg).ber,b.ber));
cfg = opts;
cfg.responsivity = 0.55;
assert(~isequal(uwld_scenario_scan(cfg).ber,b.ber));
cfg = opts;
cfg.fec_threshold = 0.03;
assert(~isequal(uwld_scenario_scan(cfg).min_P_tx_W,b.min_P_tx_W));

on = struct('power_reference','on');
r = uwld_ber_mitigation(4.1e-6,2e-6,on);
same = uwld_ber_mitigation(2.05e-6,2e-6);
assert(abs(r.baseline_ber-0.402841116)<1e-9 && isequaln(r.bers,same.bers));
assert(isnan(r.bers(3)) && r.ldpc.codeword_failures==6);
clean = uwld_ber_mitigation(20e-6,2e-6,on);
assert(clean.ldpc.info_bits==194400 && clean.ldpc.errors==0 && clean.ldpc.codeword_failures==0);
fprintf('BER on=4.1 uW average=2.05 uW: analytic %.8f, LDPC %.8f\n',r.baseline_ber,r.bers(2));

edges = (-25:25)*1e-3;
n = numel(edges)-1;
optical.edges_m = edges;
optical.x_m = (edges(1:end-1)+edges(2:end))/2;
optical.scattering.map_w = ones(n)*2e-9;
optical.waves = {struct('ballistic_map_w',cat(3,ones(n)*1e-9,ones(n)*4e-9))};
p = uwld_centered_aperture_power(optical,1,20e-3);
assert(max(abs(p - pi*20^2*[3;6]*1e-9))<1e-17);
assert(isempty(uwld_centered_aperture_power(optical,1,26e-3)));
on.aperture_power_on_W = p;
with_disk = uwld_ber_mitigation(4.1e-6,2e-6,on);
assert(abs(with_disk.bers(3)-mean(0.5*erfc(.30*.80*p/(2*sqrt(2)*2e-6))))<1e-14);
fprintf('APERTURE uniform two-frame analytic agreement, uncovered disk rejected\n');

tmp = [tempname '.json'];
fileCleanup = onCleanup(@() delete(tmp));
write_json(tmp,'{"calibration_date":"2026-11-27"}');
assert(~uwld_calibration(tmp).calibrated);
full = ['{"calibration_date":"2026-99-99","detector":' ...
    '{"responsivity_a_w":0.32,"coupling":0.76,"decision_noise_rms_a":0.000003}}'];
write_json(tmp,full);
assert(~uwld_calibration(tmp).calibrated);
write_json(tmp,strrep(full,'2026-99-99','2026-02-29'));
assert(~uwld_calibration(tmp).calibrated);
write_json(tmp,strrep(full,'2026-99-99','2024-02-29'));
assert(uwld_calibration(tmp).calibrated && ~uwld_calibration().calibrated);
write_json(tmp,'{"calibration_date":"2026-11-27","detector":{"responsivity_a_w":0.32}}');
assert(~uwld_calibration(tmp).calibrated && strcmp(uwld_calibration(tmp).status,'标定记录未完整'));
fprintf('CALIBRATION date-only and invalid dates rejected, complete leap date accepted\n');

fig = uwld_app('off');
uiCleanup = onCleanup(@() delete(fig));
btn = findall(fig,'-property','ButtonPushedFcn','-property','Text');
scanBtn = btn(find(arrayfun(@(z)contains(string(z.Text),'运行多场景扫描'),btn),1));
scanTable = findall(fig,'Type','uitable');
scanTable = scanTable(find(arrayfun(@(z)any(strcmp(z.ColumnName,'最大距离(m)')),scanTable),1));
feval(scanBtn.ButtonPushedFcn,scanBtn,[]);
before = scanTable.Data;
edit = findall(scanBtn.Parent,'-property','ValueDisplayFormat');
noise = edit(find(arrayfun(@(z)isequal(z.Layout.Row,10),edit),1));
noise.Value = 40;
feval(scanBtn.ButtonPushedFcn,scanBtn,[]);
assert(~isempty(before) && ~isequal(before,scanTable.Data));

berBtn = btn(find(arrayfun(@(z)contains(string(z.Text),'计算所有方案'),btn),1));
berTable = findall(fig,'Tag','uwld_ber_results');
feval(berBtn.ButtonPushedFcn,berBtn,[]);
assert(strcmp(berTable.Data{1,2},'4.028e-01') && strcmp(berTable.Data{3,2},'待积分'));
assert(contains(berTable.Data{2,3},'6/6 码字失败'));
onInput = findall(fig,'Tag','uwld_ber_on_power');
onInput.Value = 20;
feval(berBtn.ButtonPushedFcn,berBtn,[]);
assert(strcmp(berTable.Data{2,2},'未观测到误码') && contains(berTable.Data{2,3},'0/194400'));
curveBtn = btn(find(arrayfun(@(z)strcmp(string(z.Text),'功率-BER 曲线扫描'),btn),1));
feval(curveBtn.ButtonPushedFcn,curveBtn,[]);
curve = findall(fig,'Type','line','DisplayName','基准OOK');
assert(max(abs(curve.YData - 0.5*erfc(.30*.80*curve.XData*1e-6/(2*sqrt(2)*2e-6))))<1e-14);
fprintf('GUI scan table responds to noise, BER labels and power curve agree\n');

% Exercise the real import callback with a small wide-window analytic run.
fixture = tempname;
mkdir(fixture);
fixtureCleanup = onCleanup(@() remove_fixture(fixture));
pickFolder = fullfile(fixture,'uigetdir.m');
write_json(pickFolder,sprintf('function folder=uigetdir(varargin)\nfolder=fileparts(mfilename(''fullpath''));\nend\n'));
p = uwld_defaults();
p.mode = 'preview';
p.window_m = 50e-3;
runs = uwld_run(p);
save(fullfile(fixture,'仿真结果.mat'),'runs');
addpath(fixture,'-begin');
loadBtn = btn(find(arrayfun(@(z)strcmp(string(z.Text),'载入结果'),btn),1));
feval(loadBtn.ButtonPushedFcn,loadBtn,[]);
feval(berBtn.ButtonPushedFcn,berBtn,[]);
assert(contains(berTable.Data{3,3},'积分 1 帧') && ~strcmp(berTable.Data{3,2},'待积分'));
fprintf('GUI wide-window result reaches the aperture integration path\n');

d = dir(fullfile(root,'结果','UWLD_20261125_195750*'));
runs = uwld_load_results(fullfile(d(1).folder,d(1).name));
s = uwld_receiver_session(runs{1},1,"medium");
assert(nnz(s.included)==96 && s.ook.total_payload_bits==3827712);
assert(isequal(s.ook.total_errors(:),[1565384;1555405;1569290]));
fprintf('LEGACY replay 96 frames, 3827712 bits, 1565384 / 1555405 / 1569290 errors\n');
fprintf('PASS\n');
end

function write_json(file, contents)
fid = fopen(file,'w');
assert(fid~=-1);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s',contents);
end

function remove_fixture(folder)
if contains(path,folder), rmpath(folder); end
clear uigetdir
for name = ["uigetdir.m","仿真结果.mat"]
    file = fullfile(folder,name);
    if isfile(file), delete(file); end
end
rmdir(folder);
end
