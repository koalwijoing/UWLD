function runs = uwld_load_results(folder)
% 读取 MATLAB 导出目录或受支持的 Python 仿真结果目录。
arguments
    folder (1,1) string
end
assert(isfolder(folder),'请选择已有的仿真结果目录。');
mat_file = fullfile(folder,'仿真结果.mat');
if isfile(mat_file)
    stored = load(mat_file,'runs');
    assert(isfield(stored,'runs'),'MAT 文件缺少仿真结果 runs。');
    runs = stored.runs;
else
    runs = uwld_import_python(folder);
end
if ~iscell(runs), runs = {runs}; end
assert(~isempty(runs) && all(cellfun(@(r) isstruct(r) && isscalar(r) && ...
    all(isfield(r,{'parameters','time_s','wave_seeds','waves','aperture_radii_m'})),runs),'all'), ...
    '所选目录缺少有效的仿真序列。');
end
