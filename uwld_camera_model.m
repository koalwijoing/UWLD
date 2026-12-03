function [motion,truth] = uwld_camera_model(p)
% Resolve new-run policies while allowing results without these fields.
motion = read_policy(p,'halo_motion',["fixed","comoving","auto"],"fixed");
truth = read_policy(p,'truth_reference',["joint","ballistic","auto"],"joint");
isReference = isfield(p,'distance_m') && isfield(p,'mode') && ...
    abs(p.distance_m-5)<1e-9 && strcmp(p.mode,'physics');
if motion=="auto"
    motion = "fixed";
    if isReference, motion = "comoving"; end
end
if truth=="auto"
    truth = "joint";
    if isReference, truth = "ballistic"; end
end
end

function value = read_policy(p,name,allowed,fallback)
value = fallback;
if isfield(p,name)
    value = string(p.(name));
    assert(isscalar(value) && ismember(value,allowed), ...
        'UWLD:CameraModel','参数 %s 的取值无效。',name);
end
end
