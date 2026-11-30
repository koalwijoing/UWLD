function [x,d,arc,code,peak,dn]=p6_advance(x,d,b,L,medium)
if isempty(medium)
    [x,d,arc,code,peak]=s3_advance(x,d,b,L,[]);
    dn=zeros(size(arc));
else
    [x,d,arc,code,peak,dn]=p6_ray_mex(x,d,b,medium);
end
end
