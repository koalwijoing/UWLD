function runs = uwld_load_results(folder)
% 读取 MATLAB 导出目录或受支持的 Python 仿真结果目录。
arguments
    folder (1,1) string
end
assert(isfolder(folder),'请选择已有的仿真结果目录。');
% 导出先写到 .partial。该阶段的 MAT 可能早于 CSV 和配置发布。
[~,~,suffix] = fileparts(regexprep(folder,'[\\/]+$',''));
assert(~strcmpi(suffix,'.partial'),'UWLD:IncompleteExport','所选目录仍在导出中或导出尚未完成。');
mat_file = fullfile(folder,'仿真结果.mat');
if isfile(mat_file)
    stored = load(mat_file,'runs');
    assert(isfield(stored,'runs'),'MAT 文件缺少仿真结果 runs。');
    runs = stored.runs;
else
    runs = uwld_import_python(folder);
end
if ~iscell(runs), runs = {runs}; end
assert(~isempty(runs),'UWLD:ResultShape','所选目录缺少有效的仿真序列。');
for j = 1:numel(runs)
    validate_run(runs{j},j);
end
end

function validate_run(r,index)
% 进入主界面或回放前核对两者共同读取的结果结构。
require_fields(r,{'parameters','time_s','wave_seeds','waves','aperture_radii_m', ...
    'x_m','edges_m','scattering','series'},index);
p = r.parameters;
require_fields(p,{'subharmonic_levels','distance_m','wavelength_m','display', ...
    'mode','mie','scattering','fps','window_m','input_w'},index);
uwld_receiver_settings(p);
uwld_camera_model(p);
t = r.time_s;
n = numel(r.x_m);
nt = numel(t);
ns = numel(r.wave_seeds);
nr = numel(r.aperture_radii_m);
assert(isnumeric(t) && isvector(t) && nt>0 && all(isfinite(t)) && all(diff(t)>0) && ...
    isnumeric(r.x_m) && isvector(r.x_m) && n>=4 && all(isfinite(r.x_m)) && all(diff(r.x_m)>0) && ...
    isnumeric(r.edges_m) && numel(r.edges_m)==n+1 && ...
    isnumeric(r.wave_seeds) && isvector(r.wave_seeds) && ns>0 && all(isfinite(r.wave_seeds)) && ...
    isnumeric(r.aperture_radii_m) && isvector(r.aperture_radii_m) && nr>0 && ...
    all(isfinite(r.aperture_radii_m) & r.aperture_radii_m>0) && ...
    iscell(r.waves) && numel(r.waves)==ns && iscell(r.series) && numel(r.series)==ns, ...
    'UWLD:ResultShape','第 %d 项的时间、网格、种子或孔径结构无效。',index);
require_fields(r.scattering,{'map_w','map_se_w','map_half_se_w','relative_l2_se','relative_half_l2_se'},index);
assert(isnumeric(r.scattering.map_w) && isequal(size(r.scattering.map_w),[n n]) && ...
    isequal(size(r.scattering.map_se_w),[n n]), ...
    'UWLD:ResultShape','第 %d 项的散射图尺寸与光场网格不符。',index);
if strcmp(p.display,'half')
    assert(mod(n,2)==0 && isequal(size(r.scattering.map_half_se_w),[n/2 n/2]), ...
        'UWLD:ResultShape','第 %d 项缺少匹配的合并网格散射标准误。',index);
end
metricFields=["center_x_m","center_y_m","aperture"+(1:nr)+"_joint_w"];
for j=1:ns
    require_fields(r.waves{j},{'ballistic_map_w','metrics'},index);
    w=r.waves{j};
    assert(isnumeric(w.ballistic_map_w) && ndims(w.ballistic_map_w)<=3 && ...
        size(w.ballistic_map_w,1)==n && size(w.ballistic_map_w,2)==n && size(w.ballistic_map_w,3)==nt && ...
        istable(w.metrics) && height(w.metrics)==nt && all(ismember(metricFields,string(w.metrics.Properties.VariableNames))), ...
        'UWLD:ResultShape','第 %d 项的第 %d 个光场与网格或逐帧记录不符。',index,j);
    st=r.series{j};
    require_fields(st,{'seed','mean_w','sd_w','scintillation','centroid_rms_m','mean_width_m'},index);
    assert(numel(st.mean_w)==nr && numel(st.sd_w)==nr && numel(st.scintillation)==nr && ...
        numel(st.mean_width_m)==2, 'UWLD:ResultShape','第 %d 项的第 %d 个结果摘要尺寸无效。',index,j);
end
if isfield(r,'execution')
    require_fields(r.execution,{'elapsed_s','wave_cache_hits','scatter_cache_hit'},index);
end
end

function require_fields(value,fields,index)
assert(isstruct(value) && isscalar(value) && all(isfield(value,fields)), ...
    'UWLD:ResultShape','第 %d 项结果的结构或必要字段不完整。',index);
end
