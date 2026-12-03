function stamp = uwld_version_stamp
% 对本次计算和主要读取入口记录实际执行源文件，覆盖未提交修改。
entries = ["uwld_run","uwld_defaults","uwld_wave","uwld_turbulence_geometry", ...
    "uwld_source_pointing","uwld_scatter","uwld_scatter_phase","uwld_mie_sphere", ...
    "uwld_cache","uwld_receiver_settings","uwld_receiver_noise","uwld_ook_midpoint_ber","uwld_replay_ook", ...
    "uwld_replay_ook_ldpc","uwld_cir_replay","uwld_localize","uwld_tracking", ...
    "uwld_guarded_tracker","uwld_ldpc_codec","uwld_camera_model","uwld_halo_frame"];
hashes = struct();
for name = entries
    hashes.(name) = hash_file(which(name));
end
hashes.petzold_average_particle_csv = hash_file(fullfile(fileparts(mfilename('fullpath')), ...
    '参数','petzold_average_particle.csv'));
stamp = struct('matlab_release',version('-release'),'files_sha256',hashes);
end

function hash = hash_file(file)
    fid = fopen(file,'rb');
    assert(fid>=0,'无法读取计算源码或参数表 %s。',file);
    closer = onCleanup(@() fclose(fid));
    bytes = fread(fid,Inf,'*uint8');
    md = java.security.MessageDigest.getInstance('SHA-256');
    md.update(typecast(bytes,'int8'));
    hex = dec2hex(typecast(md.digest(),'uint8'),2).';
    hash = lower(hex(:).');
    clear closer
end
