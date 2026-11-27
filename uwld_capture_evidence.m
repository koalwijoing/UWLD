function e = uwld_capture_evidence(camera_e,camera_axis_m,windows,positions)
% 逐帧计算全窗响应。K帧滚动累积使用当帧和此前的帧，尚未填满时记 NaN。
arguments
    camera_e {mustBeNumeric,mustBeReal,mustBeFinite}
    camera_axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    windows (1,:) double {mustBeInteger,mustBeMember(windows,[1 2 4])}
    positions (1,1) logical = true
end
axis_m = double(camera_axis_m(:));
n = numel(axis_m);
F = size(camera_e,3);
assert(n>=7 && ndims(camera_e)<=3 && isequal([size(camera_e,1),size(camera_e,2)],[n n]) ...
    && all(diff(axis_m)>0) && all(abs(diff(axis_m)-mean(diff(axis_m))) < 1e-8*mean(diff(axis_m))));
kernel = exp(-0.5*((-9:9)/3).^2);
kernel = kernel/sum(kernel);
edge_scale = sqrt(conv2(kernel(:).^2,kernel.^2,ones(n),'same'));
depth = max(windows);
history = zeros(n,n,depth);
peaks = nan(F,numel(windows));
xy = nan(F,2,numel(windows));
for t=1:F
    frame = double(camera_e(:,:,t));
    centered = frame-median(frame(:));
    noise = max(1.4826*median(abs(centered(:))),eps(max(1,max(abs(frame(:))))));
    response = conv2(kernel(:),kernel,centered,'same') / noise;
    history(:,:,mod(t-1,depth)+1) = response;
    for j=1:numel(windows)
        K = windows(j);
        if t<K, continue; end
        if K==1
            integrated = response;
        else
            idx = mod(t-K:t-1,depth)+1;
            integrated = sum(history(:,:,idx),3)/sqrt(K);
        end
        score = integrated./edge_scale;
        [peaks(t,j),index] = max(score(:));
        if ~positions || peaks(t,j)<=1, continue; end
        [row,col] = ind2sub([n n],index);
        rr = max(1,row-8):min(n,row+8);
        cc = max(1,col-8):min(n,col+8);
        disk = (rr(:)-row).^2 + (cc-col).^2 <= 64;
        w = max(integrated(rr,cc)-edge_scale(rr,cc),0).*disk;
        mass = sum(w,'all');
        xy(t,:,j) = [sum(w,1)*axis_m(cc),sum(w,2).'*axis_m(rr)]/mass;
    end
end
e = struct('windows',windows,'peaks',peaks,'xy_m',xy);
end
