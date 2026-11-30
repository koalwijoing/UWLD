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
cleaner = onCleanup(@() fclose(fid));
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
