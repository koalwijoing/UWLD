function [value,hit] = uwld_cache(stage,p,force,compute)
% Reuse only exact inputs and matching solver code in this MATLAB release.
folder = fullfile(fileparts(mfilename('fullpath')),'缓存');
hit = false;
switch stage
    case 'wave'
        files = {'uwld_wave','uwld_turbulence_geometry','uwld_source_pointing'};
        fields = {'grid','window_m','input_w','waist_m','distance_m','wavelength_m', ...
            'water_index','frames','fps','turbulence','turbulence_spectrum', ...
            'subharmonic_levels','chi_t','epsilon','nu','omega','layers', ...
            'velocity_mode','vx_m_s','vy_m_s','wave_seed'};
        inputs = select_fields(p,fields);
        inputs.turbulence_geometry = uwld_turbulence_geometry(p);
        inputs.optional_profiles = select_fields(p,{'pointing_series','phase_profile'},true);
        for name = {'source_x_m','source_y_m','tilt_x_rad','tilt_y_rad'}
            key = name{1};
            inputs.(key) = 0;
            if isfield(p,key), inputs.(key) = p.(key); end
        end
    case 'scatter'
        files = {'uwld_scatter','uwld_mie_sphere','uwld_scatter_phase','uwld_source_pointing'};
        fields = {'grid','window_m','wavelength_m','distance_m','waist_m','input_w', ...
            'water_index','absorption','scattering','mie','diameter_m','particle_n', ...
            'particle_k','main_radius_m','comparison_radius_m','dual','fov_deg', ...
            'mc_seed','mc_count','packets','nee','directions'};
        inputs = select_fields(p,fields);
        inputs.launch = uwld_source_pointing(p,0);
        inputs.particle_distribution = select_fields(p,{'particle_distribution','phase_kind', ...
            'petzold_table','bubble_fraction','bubble_diameter_m','bubble_n'},true);
        if isfield(p,'phase_kind') && strcmp(p.phase_kind,'petzold')
            inputs.petzold_reference = fileread(fullfile(fileparts(folder), ...
                '参数','petzold_average_particle.csv'));
        end
    otherwise
        error('UWLD:CacheStage','无法识别缓存模块 %s。',stage);
end

path = '';
try
    parts = [{stage,version,computer,jsonencode(inputs)}, ...
        cellfun(@(f) fileread(which(f)),files,'UniformOutput',false)];
    id = sha256(jsonencode(parts));
    path = fullfile(folder,[stage '_' id '.mat']);
    if ~force && isfile(path)
        stored = load(path,'id','value');
        if isfield(stored,'id') && strcmp(stored.id,id) && isfield(stored,'value') && isstruct(stored.value)
            value = stored.value;
            hit = true;
            return
        end
    end
catch
    % Missing or unreadable cache data never prevents a new run.
end

value = compute();
info = whos('value');
if isempty(path) || info.bytes > 128*1024^2
    return
end
try
    if ~isfolder(folder), mkdir(folder); end
    partial = [tempname(folder) '.partial.mat'];
    cleanup = onCleanup(@() remove_partial(partial)); %#ok<NASGU>
    save(partial,'value','id','-v7','-nocompression');
    [moved,~] = movefile(partial,path,'f');
    if moved
        prune_cache(folder,512*1024^2);
    end
catch
    % A completed calculation stays usable if the cache directory cannot be written.
end
end

function out = select_fields(p,names,optional)
if nargin<3, optional = false; end
out = struct;
for k = 1:numel(names)
    name = names{k};
    if optional && ~isfield(p,name), continue; end
    out.(name) = p.(name);
end
end

function hash = sha256(s)
digest = java.security.MessageDigest.getInstance('SHA-256');
digest.update(typecast(unicode2native(s,'UTF-8'),'int8'));
byte = typecast(digest.digest(),'uint8');
hash = lower(reshape(dec2hex(byte,2).',1,[]));
end

function prune_cache(folder,limit)
files = dir(fullfile(folder,'*.mat'));
managed = ~cellfun(@isempty,regexp({files.name},'^(wave|scatter)_[a-f0-9]{64}\.mat$','once'));
files = files(managed);
remaining = sum([files.bytes]);
[~,order] = sort([files.datenum]);
for i = order
    if remaining <= limit, break; end
    path = fullfile(folder,files(i).name);
    if isfile(path)
        delete(path);
    end
    remaining = remaining-files(i).bytes;
end
end

function remove_partial(path)
if isfile(path)
    try, delete(path); catch, end
end
end

