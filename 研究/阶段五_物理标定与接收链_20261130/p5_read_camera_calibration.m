function cal=p5_read_camera_calibration(path)
% Validate SI metadata and an optional measured pixel-domain PSF.
input=jsondecode(fileread(path));
assert(isstruct(input) && input.schema==1);
mode=string(input.mode);
assert(ismember(mode,["pending","measured","fixture"]));
names=["pixel_m","magnification","exposure_s","quantum_efficiency","fullwell_e","dark_e_per_s", ...
    "read_e","bits","background_e_per_s","optical_tap","system_gain_dn_per_e","wavelength_m","sensor_temperature_k"];
units=["m","1","s","1","e-","e-/(pixel*s)","e- RMS","bit","e-/(pixel*s)","1","DN/e-","m","K"];
assert(isequal(sort(string(fieldnames(input.parameters))),sort(names(:))),'标定参数名不完整或存在重复。');
values=struct();
uncertainty=struct();
for i=1:numel(names)
    name=names(i);
    item=input.parameters.(name);
    assert(strcmp(item.unit,units(i)),'标定单位与模板不符。');
    if isempty(item.value)
        assert(isempty(item.standard_uncertainty));
    else
        validateattributes(item.value,{'numeric'},{'real','scalar','finite','nonnegative'});
        if ~any(name==["dark_e_per_s","read_e","background_e_per_s"]), assert(item.value>0); end
        if any(name==["quantum_efficiency","optical_tap"]), assert(item.value<=1); end
        if name=="bits", assert(item.value==fix(item.value) && item.value<=32); end
        if mode=="measured" || ~isempty(item.standard_uncertainty)
            validateattributes(item.standard_uncertainty,{'numeric'},{'real','scalar','finite','nonnegative'});
        end
    end
    values.(name)=item.value;
    uncertainty.(name)=item.standard_uncertainty;
end
if mode=="measured"
    assert(strlength(strip(string(input.device_id)))>0);
    d=datetime(input.measured_on,'InputFormat','yyyy-MM-dd','Format','yyyy-MM-dd');
    assert(~isnat(d) && strcmp(string(d),input.measured_on));
    assert(strlength(strip(string(input.record_path)))>0 && isfile(fullfile(fileparts(path),input.record_path)));
end
cal=struct('mode',mode,'usable_device_values',mode=="measured", ...
    'params',values,'uncertainty',uncertainty,'object_pixel_m',[],'psf_kernel',[]);
if ~isempty(values.pixel_m) && ~isempty(values.magnification)
    cal.object_pixel_m=values.pixel_m/values.magnification;
end
if ~isempty(input.psf_file)
    a=load(fullfile(fileparts(path),input.psf_file),'psf_kernel','sensor_pixel_m');
    k=a.psf_kernel;
    assert(isnumeric(k) && isreal(k) && ismatrix(k) && all(isfinite(k),'all') && all(k>=0,'all'));
    assert(all(mod(size(k),2)==1) && abs(sum(k,'all')-1)<=1e-6);
    assert(~isempty(values.pixel_m) && isscalar(a.sensor_pixel_m) && abs(a.sensor_pixel_m-values.pixel_m)<=1e-12*values.pixel_m);
    cal.psf_kernel=k;
end
end

