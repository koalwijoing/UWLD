function audit_r3_sampler(variant)
arguments
    variant (1,1) string {mustBeMember(variant,["archived","proposed"])} = "archived"
end
here = fileparts(mfilename('fullpath'));
research = fileparts(fileparts(here));
project = fileparts(research);
r3 = fullfile(research,'动态散射_R3_估计器验证');
addpath(project,r3,fullfile(research,'阶段六_逐路径动态CIR原型_20261130'), ...
    fullfile(research,'动态散射阶段一二_20261129'));
data = load(fullfile(r3,'原始','wave_638000_001.mat'),'p');
p = data.p;
sphere = uwld_scatter_phase(p);
invPhase = griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');

% Extract the exact local sampler text so we can inspect all 8 candidates,
% including rejected directions. The original files remain read-only.
src = fileread(fullfile(r3,'r3_conditional.m'));
start = strfind(src,'function [v,pdf,qmix,valueNorm] = r3_multiple(');
assert(isscalar(start));
folder = tempname;
mkdir(folder);
probe = fullfile(folder,'r3_multiple.m');
f = fopen(probe,'w','n','UTF-8');
assert(f>0);
src = src(start:end);
if variant == "proposed"
    src = trial_geometry(src);
end
fprintf(f,'%s',src);
fclose(f);
cleanup = onCleanup(@() clean_probe(folder,probe)); %#ok<NASGU>
addpath(folder);
[~,~,ext] = fileparts(which('r3_multiple'));
assert(strcmp(ext,'.m') && strcmp(which('r3_multiple'),probe));

% Force the middle proposal selector while scanning all local variates.
n = 10000;
stream = RandStream('mt19937ar','Seed',701101);
u = rand(stream,n,8,3);
u(:,:,1) = 5/8+u(:,:,1)/8;
inc = repmat([0 0 1],n,1);
d = 0.002;
x = repmat([0 0 p.distance_m-d],n,1);
[v,~,q] = r3_multiple(sphere,invPhase,x,inc,u,p);
xy = d*v(:,1:2)./v(:,3);
maxxy = max(abs(xy),[],2);
inMid = maxxy>.003 & maxxy<=.008;
fprintf('%s middle branch: %d draws, %.5f in intended annulus, signed mean x %.5f mm.\n', ...
    variant,length(q),mean(inMid),mean(xy(:,1))*1000);
if variant == "proposed"
    assert(all(inMid) && abs(mean(xy(:,1)))<0.0001);
end

muRef = 0.5*sum(diff(sphere.unique_cdf).*(sphere.cdf_mu(1:end-1)+sphere.cdf_mu(2:end)));
mu2Ref = sum(diff(sphere.unique_cdf).*(sphere.cdf_mu(1:end-1).^2+ ...
    sphere.cdf_mu(1:end-1).*sphere.cdf_mu(2:end)+sphere.cdf_mu(2:end).^2))/3;
fprintf('Mie CDF mass %.12f, mean %.12f, second moment %.12f.\n', ...
    sum(diff(sphere.unique_cdf)),muRef,mu2Ref);
distances = [.001 .002 .01 .1 .6];
stats = zeros(numel(distances),7);
for j = 1:numel(distances)
    reps = 150000;
    x = repmat([0 0 p.distance_m-distances(j)],reps,1);
    inc = repmat([0 0 1],reps,1);
    raw = rand(stream,reps,8,3);
    [v,pdf,q] = r3_multiple(sphere,invPhase,x,inc,raw,p);
    w = pdf./q;
    x0 = mean(reshape(w,reps,8),2);
    x1 = mean(reshape(w.*v(:,3),reps,8),2);
    x2 = mean(reshape(w.*v(:,3).^2,reps,8),2);
    stats(j,:) = [distances(j),mean(x0),std(x0)/sqrt(reps), ...
        mean(x1),std(x1)/sqrt(reps),mean(x2),std(x2)/sqrt(reps)];
end
T = array2table(stats,'VariableNames',{'depth_m','mass','mass_se','mu','mu_se','mu2','mu2_se'});
disp(T);
writetable(T,fullfile(here,"实际Mie采样复核_"+variant+".csv"));
end

function src = trial_geometry(src)
% Test the proposed geometry locally, keeping the archived IID mixture.
before = 'uu=u(idx,:);';
after = ['uu=u(idx,:); lower=[0,cumsum(wts(1:end-1))]; ' ...
    'uu(:,1)=(uu(:,1)-lower(h))/wts(h);'];
src = strrep(src,before,after);
src = strrep(src,'w=inner-ring','w=ring-inner');
src = strrep(src,'tx(i1)=-inner+w*uu(i1,2); ty(i1)=-inner+0.016*uu(i1,3);', ...
    'tx(i1)=-ring+w*uu(i1,2); ty(i1)=-ring+0.016*uu(i1,3);');
src = strrep(src,'tx(i2)=ring+w*uu(i2,2); ty(i2)=-inner+0.016*uu(i2,3);', ...
    'tx(i2)=inner+w*uu(i2,2); ty(i2)=-ring+0.016*uu(i2,3);');
src = strrep(src,'tx(i3)=-ring+0.006*uu(i3,2); ty(i3)=ring+w*uu(i3,3);', ...
    'tx(i3)=-inner+0.006*uu(i3,2); ty(i3)=inner+w*uu(i3,3);');
src = strrep(src,'tx(i4)=-ring+0.006*uu(i4,2); ty(i4)=-inner+w*uu(i4,3);', ...
    'tx(i4)=-inner+0.006*uu(i4,2); ty(i4)=-ring+w*uu(i4,3);');
end

function clean_probe(folder,probe)
rmpath(folder);
delete(probe);
rmdir(folder);
end

