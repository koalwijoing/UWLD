fprintf('MATLAB_VERSION=%s\n', version);
fprintf('COMPUTER=%s\n', computer);
fprintf('PWD=%s\n', pwd);
fprintf('WHICH_UWLD=%s\n', which('uwld_localize'));
dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
w = whos(m);
for k = 1:numel(w)
    fprintf('VAR %s %s %s\n', w(k).name, mat2str(w(k).size), w(k).class);
end
fprintf('truth_col_row0 size=%s\n', mat2str(size(m.truth_col_row0)));
disp(m.truth_col_row0(1:3,:));
try
    disp(m.truth_xy_m(1:3,:));
catch e
    fprintf('no truth_xy_m: %s\n', e.message);
end
d = m.camera_e;
fprintf('camera_e class=%s dims=%s\n', class(d), mat2str(size(d)));
fprintf('camera_e(1,1,1,1)=%.6f\n', double(d(1,1,1,1)));
