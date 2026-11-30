function [x,d,s,code,peak]=u3_advance(x,d,b,L,medium)
if isempty(medium) || ~medium.use_mex
    [x,d,s,code,peak]=s3_advance(x,d,b,L,medium);
else
    [x,d,s,code,peak]=u3_ray_mex(x,d,b,medium);
end
end
