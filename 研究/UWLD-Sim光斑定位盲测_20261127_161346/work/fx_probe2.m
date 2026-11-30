dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
x = m.x_m; y = m.y_m;
fprintf('x_m(1)=%.15f x_m(end)=%.15f pitch=%.15f\n', x(1), x(end), (x(end)-x(1))/(numel(x)-1));
xc = ((1:144)-72.5)/6; yc = (72.5-(1:144))/6;
fprintf('max|x_m-xc|=%.3g max|y_m-yc|=%.3g\n', max(abs(x-xc)), max(abs(y-yc)));
tr = m.truth_col_row0; e = m.truth_xy_m;
pitch = 1/6;
col_pred = e(:,1)/pitch + 71.5; row_pred = 71.5 - e(:,2)/pitch;
fprintf('max|col_pred-truth|=%.3g max|row_pred-truth|=%.3g\n', max(abs(col_pred-tr(:,1))), max(abs(row_pred-tr(:,2))));
fprintf('truth_col0 range [%.3f %.3f], truth_row0 range [%.3f %.3f]\n', min(tr(:,1)), max(tr(:,1)), min(tr(:,2)), max(tr(:,2)));
cw = m.clean_w;
c = m.camera_e;
for dose = 1:3
    mx = zeros(100,1); mn = zeros(100,1);
    for f = 1:100
        a = double(c(:,:,f,dose));
        mx(f) = max(a(:)); mn(f) = min(a(:));
    end
    fprintf('dose %d camera_e max range [%.1f %.1f] min range [%.1f %.1f]\n', dose, min(mx), max(mx), min(mn), max(mn));
end
pw = squeeze(cw(:,:,1));
fprintf('clean_w frame1: max=%.6g sum=%.6g border_mean=%.6g\n', max(pw(:)), sum(pw(:)), mean([pw(1:8,:); pw(end-7:end,:)],'all'));
a11 = double(c(:,:,1,1));
fprintf('camera_e frame1 high: border median=%.4f mean=%.4f\n', median([a11(1:8,:); a11(end-7:end,:)]), mean(a11(:)));
% check gain relationship
g = 5e9;
pred = g*pw + 12;
fprintf('max|camera_e - (g*clean_w+12)| = %.4g (single roundoff expected)\n', max(abs(a11(:)-pred(:))));
fprintf('cameraSettings fields: '); disp(fieldnames(m.cameraSettings)');
fprintf('sequence_info fields: '); disp(fieldnames(m.sequence_info)');
