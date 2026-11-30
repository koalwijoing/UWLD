dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
si = m.sequence_info;
pitch = si.pixel_pitch_m;
fprintf('pixel_pitch_m=%.15g\n', pitch);
fprintf('sequence_info level=%d seed=%d split=%s\n', si.level, si.wave_seed, si.split);
x = m.x_m; y = m.y_m;
fprintf('x_m first=%.15g last=%.15g\n', x(1), x(end));
fprintf('y_m first=%.15g last=%.15g\n', y(1), y(end));
fprintf('max|y_m - fliplr(-x_m)| = %.3g\n', max(abs(y - fliplr(-x))));
tr = m.truth_col_row0; e = m.truth_xy_m;
col_pred = e(:,1)/pitch + 71.5; row_pred = 71.5 - e(:,2)/pitch;
fprintf('truth map: max|col_pred-truth|=%.3g max|row_pred-truth|=%.3g\n', max(abs(col_pred-tr(:,1))), max(abs(row_pred-tr(:,2))));
cw = m.clean_w;
for f = [1 2 100]
    p = cw(:,:,f);
    mass = sum(p,'all');
    c1 = sum(p,1)*(1:144)'/mass; r1 = (1:144)*sum(p,2)/mass;
    fprintf('frame %d clean_w centroid col0=%.12f row0=%.12f truth=%.12f,%.12f\n', f, c1-1, r1-1, tr(f,1), tr(f,2));
end
c = double(m.camera_e);
g = 5e9;
for dose = 1:3
    a = c(:,:,1,dose); pw = cw(:,:,1);
    pred = g*pw + 12;
    diff = a - pred;
    border = [diff(1:8,:); diff(end-7:end,:)];
    fprintf('dose %d: mean(diff)=%.4f sd=%.3f; border mean=%.4f sd=%.3f; mean expected e=%.1f\n', dose, mean(diff(:)), std(diff(:)), mean(border(:)), std(border(:)), mean(pred(:)));
end
