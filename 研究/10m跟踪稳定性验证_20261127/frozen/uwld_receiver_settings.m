function c = uwld_receiver_settings(parameters)
% Read receiver settings in SI units, with compatible defaults for old cases.
if nargin < 1, parameters = struct(); end
defaults = uwld_defaults();
c = struct('responsivity_a_w',defaults.responsivity_a_w, ...
    'coupling',defaults.coupling,'decision_noise_rms_a',defaults.decision_noise_rms_a);
for name = ["responsivity_a_w","coupling","decision_noise_rms_a"]
    if isfield(parameters,name), c.(name) = parameters.(name); end
end
validateattributes(c.responsivity_a_w,{'numeric'},{'real','scalar','finite','positive'}, ...
    mfilename,'responsivity_a_w');
validateattributes(c.coupling,{'numeric'},{'real','scalar','finite','>=',0,'<=',1}, ...
    mfilename,'coupling');
validateattributes(c.decision_noise_rms_a,{'numeric'},{'real','scalar','finite','positive'}, ...
    mfilename,'decision_noise_rms_a');
end
