function cal = uwld_calibration(file)
% UWLD_CALIBRATION  读取接收机标定参数。
% 默认读取 <工程>/参数/uwld_calibration.json；字段为 null 或文件缺失时使用
% 仿真模型默认值（0.30 A/W、0.80、2 µA），并在 cal.source 中注明来源。
% calibrated 表示接收机三项参数均有数值及有效日期。
if nargin < 1 || isempty(file)
    file = fullfile(fileparts(mfilename('fullpath')), '参数', 'uwld_calibration.json');
end
cal = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',2e-6, ...
    'wavelength_nm',532,'beam_waist_mm',0.8,'fec_hard_threshold',3.8e-3, ...
    'dark_current_a',[],'bandwidth_hz',[],'measured_power_mw',[], ...
    'calibration_date','','calibrated',false,'status','默认值','source','内置默认值');
if ~isfile(file), return; end
raw = jsondecode(fileread(file));
cal.source = file;
[cal.responsivity_a_w,hasR] = pick(raw, {'detector','responsivity_a_w'}, cal.responsivity_a_w, [1e-3 5]);
[cal.coupling,hasEta] = pick(raw, {'detector','coupling'}, cal.coupling, [1e-4 1]);
[cal.decision_noise_rms_a,hasNoise] = pick(raw, {'detector','decision_noise_rms_a'}, ...
    cal.decision_noise_rms_a, [1e-12 1e-2]);
cal.dark_current_a = pick(raw, {'detector','dark_current_a'}, [], [0 Inf]);
cal.bandwidth_hz = pick(raw, {'detector','bandwidth_hz'}, [], [realmin Inf]);
cal.measured_power_mw = pick(raw, {'transmitter','measured_power_mw'}, [], [realmin Inf]);
cal.wavelength_nm        = pick(raw, {'transmitter','wavelength_nm'},     cal.wavelength_nm,        [200 2000]);
cal.beam_waist_mm        = pick(raw, {'transmitter','beam_waist_mm'},     cal.beam_waist_mm,        [1e-3 100]);
cal.fec_hard_threshold = pick(raw, {'reference_ber','fec_hard_threshold'}, cal.fec_hard_threshold, [realmin 0.5]);
d = '';
if isfield(raw,'calibration_date') && ischar(raw.calibration_date), d = raw.calibration_date; end
cal.calibration_date = d;
provided = [hasR hasEta hasNoise];
% 旧模板已填入三个模型默认值，并在备注中明确了来源。
if isfield(raw,'note') && ischar(raw.note) && contains(raw.note,'以下默认值来自项目仿真模型设定')
    provided = provided & [cal.responsivity_a_w~=0.30, cal.coupling~=0.80, cal.decision_noise_rms_a~=2e-6];
end
cal.calibrated = all(provided) && valid_date(d);
if cal.calibrated
    cal.status = '已记录实测标定';
elseif any(provided)
    cal.status = '标定记录未完整';
end
end

function ok = valid_date(d)
ok = false;
if isempty(regexp(d, '^\d{4}-\d{2}-\d{2}$', 'once')), return; end
y = str2double(d(1:4)); m = str2double(d(6:7)); day = str2double(d(9:10));
if y<1 || m<1 || m>12, return; end
ok = day>=1 && day<=eomday(y,m);
end

function [v,provided] = pick(s, path, def, lim)
v = def;
provided = false;
for i = 1:numel(path)
    if ~isstruct(s) || ~isfield(s, path{i}), return; end
    s = s.(path{i});
end
if isstruct(s) && isfield(s, 'value'), s = s.value; end
if isempty(s), return; end
assert(isnumeric(s) && isscalar(s) && isreal(s) && isfinite(s) && s>=lim(1) && s<=lim(2), ...
    '标定参数 %s 需为 [%g, %g] 内的有限实数。',strjoin(path,'.'),lim(1),lim(2));
v = double(s);
provided = true;
end
