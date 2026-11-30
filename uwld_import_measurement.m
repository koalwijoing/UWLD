function data = uwld_import_measurement(folder)
% 真值、相机与通信记录保留各自采样时间。实测 BER 直接由同步比特对计算。
arguments
    folder (1,1) string
end
assert(isfolder(folder),'实测资料目录不存在。');
data = struct('folder',folder,'metadata',struct(),'power',table(),'bits',table(), ...
    'camera',table(),'errors',NaN,'bit_count',0,'ber',NaN);
meta = fullfile(folder,'metadata.json');
if isfile(meta), data.metadata = jsondecode(fileread(meta)); end
powerfile = fullfile(folder,'power.csv');
if isfile(powerfile)
    t = readtable(powerfile);
    assert(all(ismember(["time_s","power_w"],string(t.Properties.VariableNames))), ...
        '功率文件须有 time_s、power_w 两列。');
    validateattributes(t.time_s,{'numeric'},{'real','finite','vector','increasing'});
    validateattributes(t.power_w,{'numeric'},{'real','finite','vector','nonnegative'});
    data.power = t;
end
bitfile = fullfile(folder,'bits.csv');
if isfile(bitfile)
    t = readtable(bitfile);
    assert(all(ismember(["tx_bit","rx_bit"],string(t.Properties.VariableNames))) && ...
        all(ismember(t.tx_bit,[0 1]) & ismember(t.rx_bit,[0 1])), ...
        '比特文件须按同步判决结果提供逐比特 tx_bit、rx_bit（0 或 1）。');
    data.bits = t;
    data.bit_count = height(t);
    data.errors = nnz(t.tx_bit~=t.rx_bit);
    if data.bit_count>0, data.ber = data.errors/data.bit_count; end
end
files = [dir(fullfile(folder,'camera*.mp4'));dir(fullfile(folder,'camera*.avi')); ...
    dir(fullfile(folder,'camera*.mj2'))];
assert(numel(files)<=1,'每个实测目录应有一个 camera 视频，独立批次请使用不同目录。');
if ~isempty(files)
    reader = VideoReader(fullfile(files.folder,files.name));
    rows = zeros(0,5);
    index = 0;
    while hasFrame(reader)
        seconds = reader.CurrentTime;
        frame = double(readFrame(reader));
        frame = mean(frame,3);
        base = median(frame(:));
        noise = 1.4826*median(abs(frame(:)-base));
        signal = max(frame-base-4*max(noise,eps),0);
        mass = sum(signal,'all');
        xy = [NaN NaN];
        if mass>0
            xy = [sum(signal,1)*(0:size(frame,2)-1)', ...
                sum(signal,2)'*(0:size(frame,1)-1)']/mass;
        end
        rows(end+1,:) = [index,seconds,xy,mass>0]; %#ok<AGROW>
        index = index+1;
    end
    data.camera = array2table(rows,'VariableNames',{'frame0','time_s','center_col0','center_row0','detected'});
end
assert(~isempty(data.camera) || ~isempty(data.power) || ~isempty(data.bits), ...
    '目录中没有有效的视频、功率记录或已同步判决的比特。');
end
