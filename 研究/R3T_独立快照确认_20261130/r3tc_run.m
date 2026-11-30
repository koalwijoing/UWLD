function r3tc_run(stage)
% R3-T 独立快照确认驱动（冻结协议见同目录 冻结协议.json）。
% stage=0：只计算并写入 运行前源码指纹.csv（27 项），复核其中 25 项与 R3-T 末段消融时逐项相同；不做输运。
% stage=1：复核指纹后，在 6 个快照上各跑 12 个配对组（legacy 与 R3-T），保存逐组原始 MAT，逐组核对完整性。
%          日志只记录事件数、CPU、闭账、完整性与原始文件 SHA-256，不输出功率值。
here = fileparts(mfilename('fullpath'));
research = fileparts(here);
stage6 = fullfile(research,'阶段六_逐路径动态CIR原型_20261130');
r3dir = fullfile(research,'动态散射_R3_估计器验证');
dep = fullfile(research,'动态散射估计器与应用验收_20261129');
series = fullfile(research,'阶段四配对功率矩独立验收_20261130');
short = fullfile(research,'动态散射阶段四短序列_20261129');
r3tdir = fullfile(research,'R3T_末段消融_20261130');
addpath(r3dir,dep,series,stage6);   % 与 r3_run.m、r3t_run.m 相同的路径顺序
p0 = u4_setup(dep);                 % u4_setup 追加阶段三等路径；与 r3t_run.m 一样先于指纹调用
base = jsondecode(fileread(fullfile(stage6,'冻结协议.json')));
proto = jsondecode(fileread(fullfile(here,'冻结协议.json')));
S = proto.snapshots;
assert(any(stage==[0 1]),'stage 只能为 0 或 1。');
fprintf('R3TC MATLAB %s stage=%d snapshots=%d groups/snapshot=%d\n',version,stage,numel(S),proto.groups_per_snapshot);

% 源码与协议指纹：25 项须与 R3-T 末段消融相同；stage 0 写入，stage 1 复核
[tag,listing] = fingerprint(here,stage6);
ref = read_fingerprint(fullfile(r3tdir,'运行前源码指纹.csv'));
assert(string(join_tag(ref.sha256))==string(proto.source_fingerprint.r3t_reference_tag), ...
    'R3-T 末段消融的指纹文件与其标签不符。');
mine = ~ismember(listing.name,["冻结协议(确认)","r3tc_run"]);
theirs = ~ismember(ref.name,["冻结协议(R3T)","r3t_run"]);
assert(nnz(mine)==25 && isequal(listing.name(mine),ref.name(theirs)) && ...
    isequal(listing.path(mine),ref.path(theirs)) && isequal(listing.sha256(mine),ref.sha256(theirs)), ...
    '估计器源码或阶段六协议与 R3-T 末段消融时不同，按协议中止。');
fpFile = fullfile(here,'运行前源码指纹.csv');
if stage==0
    writetable(listing,fpFile,'Encoding','UTF-8');
else
    prior = read_fingerprint(fpFile);
    assert(isequal(prior.name,listing.name) && isequal(prior.path,listing.path) && ...
        isequal(prior.sha256,listing.sha256),'源码或协议在冻结后发生变化，按协议中止。');
end
fprintf('R3TC TAG %s (%d files; 25 shared entries identical to R3T tag %s)\n', ...
    tag,height(listing),proto.source_fingerprint.r3t_reference_tag);
for i = 1:height(listing)
    fprintf('R3TC SRC %-24s %s %s\n',listing.name(i),extractBefore(listing.sha256(i),17),listing.path(i));
end
if stage==0, return; end

outdir = fullfile(here,'原始');
if ~isfolder(outdir), mkdir(outdir); end
fieldFile = fullfile(here,'冻结场核对.csv');
waves = unique([S.wave_seed],'stable');
frames = unique([S.frame]);
p = [];
weight = {};
for w = waves
    p = p0;
    p.packets = base.parents_per_group;
    p.wave_seed = w;
    p.frames = proto.field.frames_parameter;
    p.fps = proto.field.fps;
    assert(p.frames==max(frames));
    dx = p.window_m/p.grid;
    nodes = ((0:p.grid-1)-p.grid/2)*dx;
    edges = [nodes-dx/2,nodes(end)+dx/2];
    radii = [p.main_radius_m,p.comparison_radius_m];
    weight = {uwld_disk_cells(nodes,edges,dx,radii(1),[0,0]),uwld_disk_cells(nodes,edges,dx,radii(2),[0,0])};
    u7_wave_selected(p,[],@shot,frames(:).');
end

    function shot(frame,t,W,phase)
        k0 = find([S.wave_seed]==p.wave_seed & [S.frame]==frame);
        assert(isscalar(k0),'快照表中找不到 wave=%d frame=%d。',p.wave_seed,frame);
        snap = S(k0);
        assert(abs(t-snap.t_s)<1e-12,'快照时间与协议不符。');
        q = p; q.packets = base.parents_per_group;
        M = ds_medium(q,phase,base.steps);
        M.profile = 1; M.grid_half = M.half; M.use_mex = true;
        F = W*exp(-(p.absorption+p.scattering)*p.distance_m);
        Q = (F+circshift(F,-1,2))/2;
        B = (Q+circshift(Q,-1,1))/2;
        ball = [sum(B,'all'),sum(F(weight{1}.index).*weight{1}.weight),sum(F(weight{2}.index).*weight{2}.weight)];
        if frame<=20
            archived = fullfile(short,'原始帧',sprintf('wave%d_frame%03d.mat',p.wave_seed,frame));
        else
            archived = fullfile(series,'100帧独立扩展','原始',sprintf('main_%d_%03d.mat',p.wave_seed,frame));
        end
        prior = load(archived,'B');
        err = max(abs(prior.B.map_w-B),[],'all');
        errBall = max(abs(prior.B.aperture_w-ball));
        fprintf('R3TC FIELD %s wave=%d frame=%d t=%.2f s B_err=%.3g ball_err=%.3g archive=%s\n', ...
            snap.id,p.wave_seed,frame,t,err,errBall,archived);
        append_field(fieldFile,snap.id,p.wave_seed,frame,t,err,errBall,archived);
        assert(err<1e-18 && errBall<1e-18,'冻结场重建与归档不一致，按协议中止。');
        seeds = snap.mc_seeds(:).';
        assert(numel(seeds)==proto.groups_per_snapshot);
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
                    fprintf('R3TC SHA(existing) %s %s\n',name,file_sha256(out));
                    continue
                end
                t0 = cputime; w0 = tic;
                r = run(design,q,M,seed,t);
                cpu = cputime-t0; wall = toc(w0);
                slim = struct('events',r.events,'history',r.collision_history,'map_w',r.map_w, ...
                    'score_w',r.score_w(:,1:3),'closure_rel',r.closure_rel,'cpu_s',cpu,'wall_s',wall, ...
                    'order',r.order,'status',r.status,'position_m',r.position_m,'direction',r.direction, ...
                    'length_m',r.length_m,'wave_seed',p.wave_seed,'frame',frame,'t_s',t,'mc_seed',seed, ...
                    'design',char(design),'tag',tag,'snapshot',snap.id);
                atomic(out,slim);
                res.(design) = slim;
                fprintf('R3TC RUN %s %s seed=%d events=%d cpu=%.2f s wall=%.2f s closure=%.3g\n', ...
                    snap.id,design,seed,size(r.events,1),cpu,wall,r.closure_rel);
                fprintf('R3TC SHA %s %s\n',name,file_sha256(out));
            end
            report_checks(snap.id,seed,res,q);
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

    function report_checks(id,seed,res,q)
        L = res.legacy; R = res.r3t;
        same = isequal(L.order,R.order) && isequal(L.status,R.status) && ...
            isequal(L.position_m,R.position_m) && isequal(L.direction,R.direction) && isequal(L.length_m,R.length_m);
        ordL = L.events(L.events(:,3)~=2,:); ordR = R.events(R.events(:,3)~=2,:);
        sameOrd = isequaln(ordL,ordR);
        bk = [bookkeeping(L,q), bookkeeping(R,q)];
        cl = [L.closure_rel, R.closure_rel];
        fprintf('R3TC CHECK %s seed=%d final_state_identical=%d ordinary_events_identical=%d (n=%d) bookkeeping_max=%.3g closure legacy=%.3g r3t=%.3g\n', ...
            id,seed,same,sameOrd,size(ordL,1),max(bk),cl(1),cl(2));
        assert(same && sameOrd && max(bk)<1e-17 && all(abs(cl)<1e-10),'完整性检查失败，按协议中止。');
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
names = [names, "冻结协议(确认)", "冻结协议(阶段六)", "r3tc_run"];
paths = [paths; string(fullfile(here,'冻结协议.json')); string(fullfile(stage6,'冻结协议.json')); ...
    string(fullfile(here,'r3tc_run.m'))];
sha = strings(numel(paths),1);
for i = 1:numel(paths)
    sha(i) = file_sha256(paths(i));
end
T = table(names(:),paths,sha,'VariableNames',{'name','path','sha256'});
tag = join_tag(sha);
end

function tag = join_tag(sha)
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(unicode2native(char(strjoin(sha(:).','|')),'UTF-8'));
h = lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[]));
tag = h(1:16);
end

function T = read_fingerprint(path)
opts = detectImportOptions(path,'Encoding','UTF-8','Delimiter',',');
opts = setvartype(opts,{'name','path','sha256'},'string');
T = readtable(path,opts);
end

function h = file_sha256(path)
fid = fopen(path,'r'); assert(fid>0,'无法读取 %s',path);
bytes = fread(fid,Inf,'*uint8'); fclose(fid);
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(bytes);
h = string(lower(reshape(dec2hex(typecast(md.digest(),'uint8'),2).',1,[])));
end

function append_field(path,id,wave,frame,t,err,errBall,archived)
fresh = ~isfile(path);
fid = fopen(path,'a','n','UTF-8'); assert(fid>0);
if fresh, fprintf(fid,'snapshot,wave_seed,frame,t_s,B_err_W,ball_err_W,archive\n'); end
fprintf(fid,'%s,%d,%d,%.2f,%.6g,%.6g,%s\n',id,wave,frame,t,err,errBall,archived);
fclose(fid);
end

function atomic(path,s)
tmp = [path,'.partial'];
save(tmp,'-struct','s','-v7');
assert(movefile(tmp,path));
end
