function p5_verify_calibration()
root=fileparts(mfilename('fullpath'));
template=fullfile(root,'相机标定导入模板.json');
baseline=p5_read_camera_calibration(template);
assert(baseline.mode=="pending" && ~baseline.usable_device_values && isempty(baseline.object_pixel_m));
a=jsondecode(fileread(template));
a.mode='fixture';
a.parameters.pixel_m.value=5e-6;
a.parameters.magnification.value=.06;
a.psf_file='合成相机PSF_检查用.mat';
sensor_pixel_m=5e-6;
psf_kernel=[0,.1,0;.1,.6,.1;0,.1,0];
f=fullfile(root,'原始',a.psf_file);
save(f,'sensor_pixel_m','psf_kernel','-v7');
path=fullfile(root,'原始','合成标定输入_检查用.json');
write(path,a);
m=p5_read_camera_calibration(path);
assert(abs(m.object_pixel_m-83.3333333333333e-6)<1e-12 && ~m.usable_device_values);
assert(max(abs(m.psf_kernel-psf_kernel),[],'all')<1e-14);
a.parameters.pixel_m.unit='um';
invalid=fullfile(root,'原始','错误单位_检查用.json');
write(invalid,a);
try
    p5_read_camera_calibration(invalid);
    error('StageFive:ExpectedRejection','Bad units accepted.');
catch ex
    assert(contains(ex.message,'标定单位与模板不符'));
end
fprintf('PASS template, object scale, normalized PSF and bad unit check. MATLAB %s.\n',version('-release'));
end

function write(path,input)
f=fopen(path,'w','n','UTF-8');
assert(f>=0);
fprintf(f,'%s',jsonencode(input,PrettyPrint=true));
fclose(f);
end

