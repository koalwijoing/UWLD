function evidence = uwld_confirmation_evidence(camera,axis_m,positions)
% 对合成图的最亮候选，逐段记录前半窗和后半窗在该像素的证据。
arguments
    camera {mustBeNumeric,mustBeReal,mustBeFinite}
    axis_m {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector}
    positions (1,1) logical = true
end
axis_m = double(axis_m(:));
n = numel(axis_m);
F = size(camera,3);
pitch = mean(diff(axis_m));
assert(n>=7 && F>0 && ndims(camera)<=3 && ...
    isequal([size(camera,1),size(camera,2)],[n n]));
assert(pitch>0 && max(abs(diff(axis_m)-pitch))<1e-8*pitch);
kernel = exp(-.5*((-9:9)/3).^2);
kernel = kernel/sum(kernel);
edge = sqrt(conv2(kernel(:).^2,kernel.^2,ones(n),'same'));
windows = [1 4 8];
depth = max(windows);
history = zeros(n,n,depth);
peaks = nan(F,numel(windows));
xy = nan(F,2,numel(windows));
firstHalf = nan(size(peaks));
lastHalf = nan(size(peaks));
for f=1:F
    frame = double(camera(:,:,f));
    centered = frame-median(frame(:));
    noise = max(1.4826*median(abs(centered(:))),eps(max(1,max(abs(frame(:))))));
    response = conv2(kernel(:),kernel,centered,'same') / noise;
    history(:,:,mod(f-1,depth)+1) = response;
    for j=1:numel(windows)
        W = windows(j);
        if f<W, continue; end
        idx = mod(f-W:f-1,depth)+1;
        integrated = sum(history(:,:,idx),3)/sqrt(W);
        scores = integrated./edge;
        [peaks(f,j),ix] = max(scores(:));
        [row,col] = ind2sub([n n],ix);
        if W>1
            halves = reshape(history(row,col,idx),W/2,2);
            values = sum(halves)/(sqrt(W/2)*edge(ix));
            firstHalf(f,j) = values(1);
            lastHalf(f,j) = values(2);
        end
        if ~positions || peaks(f,j)<=1, continue; end
        rr = max(1,row-8):min(n,row+8);
        cc = max(1,col-8):min(n,col+8);
        disk = (rr(:)-row).^2 + (cc-col).^2<=64;
        weights = max(integrated(rr,cc)-edge(rr,cc),0).*disk;
        mass = sum(weights,'all');
        xy(f,:,j) = [sum(weights,1)*axis_m(cc),sum(weights,2).'*axis_m(rr)]/mass;
    end
end
evidence = struct('peaks',peaks,'xy_m',xy,'windows',windows,'pitch_m',pitch, ...
    'first_half_z',firstHalf,'last_half_z',lastHalf);
end
