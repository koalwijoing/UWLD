function r3t_run(stage)
% R3-T 末段消融驱动（冻结协议见同目录 冻结协议.json）。
% stage=1：第一段 12 个配对组；stage=2：按 第一段决定.json 补足。
% 每个 MC 种子在同一冻结场上依次运行 legacy 与 R3-T（续行 β=0，末段 q_mix），
% 保存逐组原始 MAT，并逐组核对记账与两种设计的父包末态是否逐位相同。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
stage6 = fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
r3dir = fullfile(research,'动态散射_R3_估计器验证');
dep = fullfile(research,'动态散射估计器与应用验收_20261129');
series = fullfile(research,'阶段四配对功率矩独立验收_20261130');
short = fullfile(research,'动态散射阶段四短序列_20261129');
addpath(r3dir,dep,series,stage6);   % 与 r3_run.m 相同的路径顺序
base = jsondecode(fileread(fullfile(stage6,'冻结协议.json')));
proto = jsondecode(fileread(fullfile(here,'冻结协议.json')));
p = u4_setup(dep);
p.packets = base.parents_per_group;
p.wave_seed = proto.snapshot.wave_seed;
p.frames = proto.snapshot.frame;
p.fps = 25;
switch stage
    case 1
        seeds = proto.mc_seeds_stage1(:).';
    case 2
        d = jsondecode(fileread(fullfile(here,'第一段决定.json')));
        seeds = d.stage2_seeds(:).';
        if isempty(seeds), fprintf('R3T stage 2: no additional groups required.\n'); return; end
    otherwise
        error('stage 只能为 1 或 2。');
end
fprintf('R3T MATLAB %s stage=%d seeds=%s\n', version, stage, mat2str(seeds));

% 源码与协议指纹：第一段写入，第二段复核
[tag,listing] = fingerprint(here,stage6);
fpFile = fullfile(here,'运行前源码指纹.csv');
if stage==1 && ~isfile(fpFile)
    writetable(listing,fpFile,'Encoding','UTF-8');
else
    prior = readtable(fpFile,'TextType','string','Encoding','UTF-8');
    assert(isequal(prior.sha256,listing.sha256),'源码或协议在两段之间发生变化，按协议中止。');
end
fprintf('R3T TAG %s (%d files)\n', tag, height(listing));
for i = 1:height(listing)
    fprintf('R3T SRC %-24s %s %s\n', listing.name(i), extractBefore(listing.sha256(i),17), listing.path(i));
end
outdir = fullfile(here,'原始');
if ~isfolder(outdir), mkdir(outdir); end
dx = p.window_m/p.grid;
nodes = ((0:p.grid-1)-p.grid/2)*dx;
edges = [nodes-dx/2,nodes(end)+dx/2];
radii = [p.main_radius_m,p.comparison_radius_m];
weight = {uwld_disk_cells(nodes,edges,dx,radii(1),[0,0]),uwld_disk_cells(nodes,edges,dx,radii(2),[0,0])};
u7_wave_selected(p,[],@shot,proto.snapshot.frame);

    function shot(frame,t,W,phase)
        q = p; q.packets = base.parents_per_group;
        M = ds_medium(q,phase,base.steps);
        M.profile = 1; M.grid_half = M.half; M.use_mex = true;
        F = W*exp(-(p.absorption+p.scattering)*p.distance_m);
        Q = (F+circshift(F,-1,2))/2;
        B = (Q+circshift(Q,-1,1))/2;
        ball = [sum(B,'all'),sum(F(weight{1}.index).*weight{1}.weight),sum(F(weight{2}.index).*weight{2}.weight)];
        archived = fullfile(short,'原始帧',sprintf('wave%d_frame%03d.mat',p.wave_seed,frame));
        prior = load(archived,'B');
        err = max(abs(prior.B.map_w-B),[],'all');
        errBall = max(abs(prior.B.aperture_w-ball));
        assert(err<1e-18 && errBall<1e-18,'冻结场重建与归档不一致。');
        fprintf('R3T FIELD wave=%d frame=%d t=%.2f s B_err=%.3g ball_err=%.3g\n',p.wave_seed,frame,t,err,errBall);
        for k = 1:numel(seeds)
            seed = seeds(k);
            order = ["legacy","r3t"];
            if mod(k,2)==0, order = fliplr(order); end   % 交替先后，平衡计时漂移
            res = struct();
            for design = order
                name = sprintf('%s_%s_%d_%03d_%d.mat',design,tag,p.wave_seed,frame,seed);
                out = fullfile(outdir,name);
                if isfile(out)
                    res.(design) = load(out);
                    continue
                end
                t0 = cputime; w0 = tic;
                r = run(design,q,M,seed,t);
                cpu = cputime-t0; wall = toc(w0);
                slim = struct('events',r.events,'history',r.collision_history,'map_w',r.map_w, ...
                    'score_w',r.score_w(:,1:3),'closure_rel',r.closure_rel,'cpu_s',cpu,'wall_s',wall, ...
                    'order',r.order,'status',r.status,'position_m',r.position_m,'direction',r.direction, ...
                    'length_m',r.length_m,'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'mc_seed',seed, ...
                    'design',char(design),'tag',tag);
                atomic(out,slim);
                res.(design) = slim;
                fprintf('R3T RUN %s seed=%d events=%d cpu=%.2f s wall=%.2f s closure=%.3g\n', ...
                    design,seed,size(r.events,1),cpu,wall,r.closure_rel);
            end
            report_checks(seed,res,q);
        end
    end

    function out = run(design,q,M,seed,t)
        if design=="legacy"
            out = p6_trace(q,[],seed,base.steps,true,medium=M,method="hybrid",time_s=t, ...
                proposal="legacy",terminal_depth_m=base.terminal_m,cone_directions=base.base_K,detail=false);
        else
            out = r3_trace(q,[],seed,base.steps,true,medium=M,method="hybrid",time_s=t, ...
                proposal="legacy",terminal_depth_m=base.terminal_m,cone_directions=base.base_K,detail=false, ...
                outer_mix=0);
        end
    end

    function report_checks(seed,res,q)
        L = res.legacy; R = res.r3t;
        same = isequal(L.order,R.order) && isequal(L.status,R.status) && ...
            isequal(L.position_m,R.position_m) && isequal(L.direction,R.direction) && isequal(L.length_m,R.length_m);
        ordL = L.events(L.events(:,3)~=2,:); ordR = R.events(R.events(:,3)~=2,:);
        sameOrd = isequaln(ordL,ordR);
        bk = [bookkeeping(L,q), bookkeeping(R,q)];
        fprintf('R3T CHECK seed=%d final_state_identical=%d ordinary_events_identical=%d (n=%d) bookkeeping_max=%.3g closure legacy=%.3g r3t=%.3g\n', ...
            seed,same,sameOrd,size(ordL,1),max(bk),L.closure_rel,R.closure_rel);
    end
end

function worst = bookkeeping(S,q)
E = S.events;
n = q.packets;
worst = 0;
for region = 1:3
    remade = accumarray(E(:,1),E(:,18).*E(:,18+region),[n 1]);
    worst = max(worst,max(abs(remade-S.score_w(:,region))));
end
mask = E(:,19)>0;
ix = min(q.grid,floor((E(mask,5)+q.window_m/2)/(q.window_m/q.grid))+1);
iy = min(q.grid,floor((E(mask,6)+q.window_m/2)/(q.window_m/q.grid))+1);
remade = accumarray([iy,ix],E(mask,18),[q.grid,q.grid]);
worst = max(worst,max(abs(remade-S.map_w),[],'all'));
end

function [tag,T] = fingerprint(here,stage6)
names = ["r3_trace","r3_conditional","r3_multiple","r3_area_dir","r3_qarea","r3_phase_pdf","qOuter", ...
    "p6_trace","p6_conditional","p6_advance","p6_ray_mex","s3_advance","ds_first_flight","ds_rotate", ...
    "ds_medium","u7_wave_selected","u4_setup","u3_setup","uwld_scatter_phase","uwld_mie_sphere", ...
    "uwld_defaults","uwld_source_pointing","uwld_turbulence_geometry","uwld_disk_cells"];
paths = strings(numel(names),1);
for i = 1:numel(names)
    w = which(char(names(i)));
    assert(~isempty(w),'找不到 %s。',names(i));
    paths(i) = string(w);
end
names = [names, "冻结协议(R3T)", "冻结协议(阶段六)", "r3t_run"];
paths = [paths; string(fullfile(here,'冻结协议.json')); string(fullfile(stage6,'冻结协议.json')); ...
    string(fullfile(here,'r3t_run.m'))];
sha = strings(numel(paths),1);
for i = 1:numel(paths)
    sha(i) = file_sha256(paths(i));
end
T = table(names(:),paths,sha,'VariableNames',{'name','path','sha256'});
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(unicode2native(char(strjoin(sha,'|')),'UTF-8'));
h = lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
tag = h(1:16);
end

function h = file_sha256(path)
fid = fopen(path,'r'); assert(fid>0,'无法读取 %s',path);
bytes = fread(fid,Inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
h = string(lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[])));
end

function atomic(path,s)
tmp = [path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end
