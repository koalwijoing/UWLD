function p6_verify_archive()
root=fileparts(mfilename('fullpath'));
files=dir(fullfile(root,'原始','*_638*_*.mat'));
runs=0; events=0;
for i=1:numel(files)
    f=files(i);
    [~,tag]=fileparts(f.name);
    k=split(string(tag),'_');
    if numel(k)~=4, continue; end
    path=fullfile(f.folder,f.name);
    q=load(path,'design','score_w','history');
    assert(string(q.design)==k(1));
    a=p6_read_arrivals(path);
    events=events+height(a);
    assert(height(a)>0);
    assert(all(a.proxy_flight_s>0 & a.gain>0 & a.scatter_order>=1));
    assert(abs(sum(a.power_w(a.in_R3mm==1))-sum(q.score_w(:,2)))<1e-15);
    assert(abs(sum(a.power_w(a.in_R055mm==1))-sum(q.score_w(:,3)))<1e-15);
    key=a.parent_id*10000+a.scatter_order;
    saved=q.history(:,1)*10000+q.history(:,2);
    [matches,which]=ismember(key,saved);
    assert(all(matches),'存在无对应碰撞顶点的接收贡献');
    cond=a.branch==2;
    assert(max(abs(a.prefix_arc_m(cond)-q.history(which(cond),9)))<1e-14);
    assert(max(abs(a.prefix_dn_m(cond)-q.history(which(cond),10)))<1e-14);
    runs=runs+1;
end
assert(runs==48);
fprintf('PASS %d archived snapshots/MC groups and %d weighted paths with matching collision history. MATLAB %s.\n',runs,events,version('-release'));
end

