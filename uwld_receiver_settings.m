function c = uwld_receiver_settings(parameters)
% Read receiver settings in SI units, with compatible defaults for old cases.
if nargin < 1, parameters = struct(); end
defaults = uwld_defaults();
names = ["responsivity_a_w","coupling","decision_noise_rms_a","noise_model", ...
    "noise_bandwidth_hz","thermal_density_a_sqrt_hz","background_power_w", ...
    "dark_current_a","apd_gain","apd_excess_factor","bit_rate","samples_per_bit","pilot_bits"];
for name = names
    c.(name) = defaults.(name);
    if isfield(parameters,name), c.(name) = parameters.(name); end
end
validateattributes(c.responsivity_a_w,{'numeric'},{'real','scalar','finite','positive'}, ...
    mfilename,'responsivity_a_w');
validateattributes(c.coupling,{'numeric'},{'real','scalar','finite','>=',0,'<=',1}, ...
    mfilename,'coupling');
validateattributes(c.decision_noise_rms_a,{'numeric'},{'real','scalar','finite','positive'}, ...
    mfilename,'decision_noise_rms_a');
c.noise_model = validatestring(c.noise_model,{'equivalent','physical'});
scalars = {'numeric'};
finite = {'real','scalar','finite'};
validateattributes(c.noise_bandwidth_hz,scalars,[finite,{'positive'}],mfilename,'noise_bandwidth_hz');
for name = ["thermal_density_a_sqrt_hz","background_power_w","dark_current_a"]
    validateattributes(c.(name),scalars,[finite,{'nonnegative'}],mfilename,char(name));
end
for name = ["apd_gain","apd_excess_factor"]
    validateattributes(c.(name),scalars,[finite,{'>=',1}],mfilename,char(name));
end
validateattributes(c.bit_rate,scalars,[finite,{'positive'}],mfilename,'bit_rate');
validateattributes(c.samples_per_bit,scalars,[finite,{'integer','>=',1,'<=',32}]);
validateattributes(c.pilot_bits,scalars,[finite,{'integer','even','>=',4}]);
if strcmp(c.noise_model,'physical')
    assert(any([c.thermal_density_a_sqrt_hz,c.background_power_w,c.dark_current_a]>0), ...
        'UWLD:ReceiverNoise','物理噪声至少需要非零的热噪声、背景光或暗电流，才能定义关电平的噪声。');
    c.noise_label = '物理噪声（按所填参数）';
else
    c.noise_label = '等效高斯噪声';
end
end
