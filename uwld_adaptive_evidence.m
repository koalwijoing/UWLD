function e = uwld_adaptive_evidence(camera,axis_m,windows,positions)
% 计算运动未补偿的全窗搜索响应，仅累加当前和先前相机帧。
arguments
    camera {mustBeNumeric,mustBeReal,mustBeFinite}
    axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    windows (1,:) double {mustBeMember(windows,[1 4 8])}
    positions (1,1) logical = true
end
axis_m = double(axis_m(:));
n = numel(axis_m);
F = size(camera,3);
pitch = mean(diff(axis_m));
assert(n>=7 && F>0 && ndims(camera)<=3 && isequal([size(camera,1),size(camera,2)],[n n]));
assert(pitch>0 && all(abs(diff(axis_m)-pitch)<1e-8*pitch) && all(diff(windows)>0));
k = exp(-0.5*((-9:9)/3).^2);
k = k/sum(k);
edge = sqrt(conv2(k(:).^2,k.^2,ones(n),'same'));
depth = max(windows);
history = zeros(n,n,depth);
peaks = nan(F,numel(windows));
xy = nan(F,2,numel(windows));
for f=1:F
    frame = double(camera(:,:,f));
    centered = frame-median(frame(:));
    noise = max(1.4826*median(abs(centered(:))),eps(max(1,max(abs(frame(:))))));
    response = conv2(k(:),k,centered,'same') / noise;
    history(:,:,mod(f-1,depth)+1) = response;
    for j=1:numel(windows)
        W = windows(j);
        if f<W, continue; end
        integrated = sum(history(:,:,mod(f-W:f-1,depth)+1),3)/sqrt(W);
        scores = integrated./edge;
        [peaks(f,j),ix] = max(scores(:));
        if ~positions || peaks(f,j)<=1, continue; end
        [row,col] = ind2sub([n n],ix);
        rr = max(1,row-8):min(n,row+8);
        cc = max(1,col-8):min(n,col+8);
        disk = (rr(:)-row).^2 + (cc-col).^2<=64;
        w = max(integrated(rr,cc)-edge(rr,cc),0).*disk;
        mass = sum(w,'all');
        xy(f,:,j) = [sum(w,1)*axis_m(cc),sum(w,2).'*axis_m(rr)]/mass;
    end
end
e = struct('peaks',peaks,'xy_m',xy,'windows',windows,'pitch_m',pitch);
end
