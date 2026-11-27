function cal = uwld_calibration(file)
% UWLD_CALIBRATION  读取接收机标定参数。
% 默认读取 <工程>/参数/uwld_calibration.json；字段为 null 或文件缺失时使用
% 仿真模型默认值（0.30 A/W、0.80、2 µA），并在 cal.source 中注明来源。
% 返回：responsivity_a_w, coupling, decision_noise_rms_a, wavelength_nm,
%       beam_waist_mm, fec_hard_threshold, calibrated（是否全部为实测值）, source。
if nargin < 1 || isempty(file)
    file = fullfile(fileparts(mfilename('fullpath')), '参数', 'uwld_calibration.json');
end
cal = struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',2e-6, ...
    'wavelength_nm',532,'beam_waist_mm',0.8,'fec_hard_threshold',3.8e-3, ...
    'calibration_date','','calibrated',false,'source','内置默认值');
if ~isfile(file), return; end
raw = jsondecode(fileread(file));
cal.source = file;
cal.responsivity_a_w     = pick(raw, {'detector','responsivity_a_w'},     cal.responsivity_a_w,     [1e-3 5]);
cal.coupling             = pick(raw, {'detector','coupling'},             cal.coupling,             [1e-4 1]);
cal.decision_noise_rms_a = pick(raw, {'detector','decision_noise_rms_a'}, cal.decision_noise_rms_a, [1e-12 1e-2]);
cal.wavelength_nm        = pick(raw, {'transmitter','wavelength_nm'},     cal.wavelength_nm,        [200 2000]);
cal.beam_waist_mm        = pick(raw, {'transmitter','beam_waist_mm'},     cal.beam_waist_mm,        [1e-3 100]);
if isfield(raw,'reference_ber') && isfield(raw.reference_ber,'fec_hard_threshold') ...
        && isnumeric(raw.reference_ber.fec_hard_threshold) && ~isempty(raw.reference_ber.fec_hard_threshold)
    cal.fec_hard_threshold = double(raw.reference_ber.fec_hard_threshold);
end
d = '';
if isfield(raw,'calibration_date') && ischar(raw.calibration_date), d = raw.calibration_date; end
cal.calibration_date = d;
% 只有填写了合法日期才视为实测标定；否则仍是模型默认值。
cal.calibrated = ~isempty(regexp(d, '^\d{4}-\d{2}-\d{2}$', 'once'));
end

function v = pick(s, path, def, lim)
v = def;
for i = 1:numel(path)
    if ~isstruct(s) || ~isfield(s, path{i}), return; end
    s = s.(path{i});
end
if isstruct(s) && isfield(s, 'value'), s = s.value; end
if isnumeric(s) && isscalar(s) && isfinite(s)
    assert(s >= lim(1) && s <= lim(2), '标定参数 %s = %g 超出合理范围 [%g, %g]。', ...
        strjoin(path, '.'), s, lim(1), lim(2));
    v = double(s);
end
end
