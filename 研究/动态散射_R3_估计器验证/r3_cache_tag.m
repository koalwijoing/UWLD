function tag = r3_cache_tag(stage6, root)
% 缓存标签：冻结协议 + 三个估计器源码的 SHA-256 前 16 位。
files = {fullfile(stage6,'冻结协议.json'), fullfile(root,'r3_trace.m'), fullfile(root,'r3_conditional.m'), fullfile(root,'qOuter.m')};
md = java.security.MessageDigest.getInstance('SHA-256');
for k=1:numel(files)
    fid=fopen(files{k},'r'); assert(fid>0);
    b=fread(fid,Inf,'*uint8'); fclose(fid);
    md.update(b);
end
dg=md.digest(); dg=mod(double(dg),256);
tag=sprintf('%02x',dg); tag=tag(1:16);
end
