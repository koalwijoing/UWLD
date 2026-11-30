function fx_dev8()
root = pwd;
h = file_sha256(fullfile(root,'lsb_localize.m'));
fprintf('lsb sha256 = %s (len %d)\n', h, strlength(string(h)));
proto = jsondecode(fileread(fullfile(root,'frozen_protocol.json')));
fprintf('match frozen = %d\n', strcmpi(string(proto.code.lsb_localize_m), string(h)));
T = read_filtered_csv('E:/UWLD/数据集/UWLD-Sim-v0.1/labels.csv', ',train,6,638000,');
fprintf('labels rows=%d ncol=%d header0=%s headerLast=%s\n', size(T.data,1), numel(T.header), T.header{1}, T.header{end});
fid = column_index(T.header,'truth_col0'); fprintf('truth_col0 col=%d first=%s\n', fid, T.data{1,fid});
M = read_filtered_csv('E:/UWLD/数据集/UWLD-Sim-v0.1/manifest.csv', ',train,6,638000,');
fprintf('manifest rows=%d ncol=%d\n', size(M.data,1), numel(M.header));
fprintf('dose col vals=%s\n', strjoin(unique(column_strings(M,'dose'))', ','));
dsRoot = 'E:/UWLD/数据集/UWLD-Sim-v0.1';
m = matfile(fullfile(dsRoot,'sequences','L6_seed638000.mat'));
si = m.sequence_info; pitch = si.pixel_pitch_m;
w = whos(m); fprintf('vars: %s\n', strjoin({w.name}, ','));
x = m.x_m; xgrid = ((1:144)-72.5)*pitch; fprintf('xgrid residual=%.3g\n', max(abs(x-xgrid)));
labFrame = column_numbers(T,'mat_frame1');
trMat = m.truth_col_row0(labFrame,:);
trCol = column_numbers(T,'truth_col0'); trRow = column_numbers(T,'truth_row0');
fprintf('label-mat truth residual max col=%.3g row=%.3g\n', max(abs(trCol-trMat(:,1))), max(abs(trRow-trMat(:,2))));
trX = column_numbers(T,'truth_x_m'); trY = column_numbers(T,'truth_y_m');
fprintf('xy mapping residual max col=%.3g row=%.3g\n', max(abs(trX/pitch+71.5-trCol)), max(abs(71.5-trY/pitch-trRow)));
maxRes = 0;
for f = 1:100
    p = m.clean_w(:,:,f); mass = sum(p,'all');
    c1 = sum(p,1)*(1:144)'/mass; r1 = (1:144)*sum(p,2)/mass;
    maxRes = max([maxRes, abs(c1-1-trCol(f)), abs(r1-1-trRow(f))]);
end
fprintf('clean_w centroid vs label max residual=%.3g\n', maxRes);
cs = m.cameraSettings; fprintf('dose_order=%s gains=%s\n', strjoin(string(cs.dose_order),','), mat2str(cs.gain_e_per_w));
manFrame = column_numbers(M,'mat_frame1'); manDose = column_numbers(M,'mat_dose1');
manGain = column_numbers(M,'gain_e_per_w'); doseStr = column_strings(M,'dose');
maxMeanDiff = 0; badDose = 0; badGain = 0;
for i = 1:size(M.data,1)
    f = manFrame(i); d = manDose(i);
    ce = double(m.camera_e(:,:,f,d));
    cw = m.clean_w(:,:,f);
    expected = manGain(i)*cw + 12;
    maxMeanDiff = max(maxMeanDiff, abs(mean(ce(:)-expected(:))));
    if ~strcmp(doseStr(i), string(cs.dose_order(d))), badDose = badDose + 1; end
    if abs(manGain(i)-cs.gain_e_per_w(d)) > 1e-9, badGain = badGain + 1; end
end
fprintf('max mean(camera_e-(gain*clean_w+12))=%.4g e ; badDose=%d badGain=%d\n', maxMeanDiff, badDose, badGain);
rows = struct('case_type',"x",'case_id',"a",'valid',false,'error_px',NaN,'note',"");
rows(end+1) = struct('case_type',"y",'case_id',"b",'valid',true,'error_px',1.5,'note',"ok");
tt = struct2table(rows);
writetable(tt, fullfile(root,'work','fx_tmp_table.csv'));
fprintf('table vars: %s\n', strjoin(tt.Properties.VariableNames, ','));
[med,p95] = median_p95([1 2 3 4 5 6 7 8 9 10 NaN]);
fprintf('median=%.3f p95=%.3f\n', med, p95);
stamp = @() char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'));
fprintf('stamp=%s\n', stamp());
end

function h = file_sha256(path)
fid = fopen(path,'r');
if fid < 0, error('无法打开文件：%s', path); end
bytes = fread(fid, Inf, '*uint8');
fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
dig = typecast(md.digest(), 'uint8');
h = upper(reshape(dec2hex(dig, 2).', 1, []));
end

function T = read_filtered_csv(csvPath, lineFilter)
fid = fopen(csvPath,'r','n','UTF-8');
if fid < 0, error('无法打开 CSV：%s', csvPath); end
cleaner = onCleanup(@() fclose(fid)); %#ok<NASGU>
hdr = fgetl(fid);
if ~ischar(hdr), error('CSV 为空：%s', csvPath); end
if double(hdr(1)) == 65279
    hdr = hdr(2:end);
end
header = strsplit(hdr, ',');
ncol = numel(header);
data = cell(0, ncol);
while true
    ln = fgetl(fid);
    if ~ischar(ln), break; end
    if ~contains(ln, lineFilter), continue; end
    parts = strsplit(ln, ',');
    if numel(parts) ~= ncol
        error('CSV 字段数与表头不符：%s', ln);
    end
    data(end+1,:) = parts; %#ok<AGROW>
end
T = struct('header', {header}, 'data', {data});
end

function idx = column_index(header, name)
idx = find(strcmp(header, name), 1);
if isempty(idx), error('CSV 缺少列：%s', name); end
end

function v = column_strings(T, name)
idx = column_index(T.header, name);
v = string(T.data(:, idx));
end

function v = column_numbers(T, name)
idx = column_index(T.header, name);
v = str2double(string(T.data(:, idx)));
end

function [med, p95] = median_p95(v)
v = v(isfinite(v));
v = sort(v(:));
if isempty(v)
    med = NaN; p95 = NaN; return
end
med = v(max(1, ceil(0.5*numel(v))));
p95 = v(max(1, ceil(0.95*numel(v))));
end
