function verify_protected_receiver(stage,index)
out = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(out));
addpath(root);
old = fullfile(root,'研究','10m通信工作区间_20261128');
q = jsondecode(fileread(fullfile(old,'验证协议.json')));
runs = uwld_load_results(fullfile(root,q.archive_case));
r = runs{1};
if strcmp(stage,'gui')
    verify_gui(runs,out);
    return
end
assert(strcmp(stage,'counts'));
d = uwld_current_replay_data(r,index,"medium",q.radius_m,IncludeProtected=true);
g = d.protected;
wave = r.wave_seeds(index);
prior = load(fullfile(old,sprintf('回放输入_%d.mat',wave)));
assert(isequal(d.included,prior.included) && isequaln(d.power_w(:,2),prior.power_w));
assert(nnz(g.included)==98 && all(g.included(d.included)));
assert(all(isfinite(g.command_xy_m),'all'));
assert(max(vecnorm(diff(g.command_xy_m,1,1),2,2)./diff(d.time_s))<=0.025+1e-12);
deep = d.included & prior.power_w<1e-6;
assert(all(g.power_w(g.included)>=1e-6));
assert(all(g.power_w(deep)>3.7e-6));
fprintf('Protected minimum: %.6f uW\n',min(g.power_w(g.included))*1e6);
% Prefix rerun checks the protection stream does not use future images.
prefix = d;
prefix.camera_e = d.camera_e(:,:,1:35);
prefix.frame0 = d.frame0(1:35);
prefix.time_s = d.time_s(1:35);
short = uwld_protected_receiver_stream(r,index,prefix);
assert(isequal(short.command_xy_m,g.command_xy_m(1:35,:)));
reference = readtable(fullfile(old,'逐种子回放.csv'));
rows = {};
for sigma = [0.20 0.40 0.45]
    for seed = q.receive_seeds(:).'+(index-1)*q.receive_seed_stride
        c = q.receiver;
        c.decision_noise_rms_a = sigma*1e-6;
        power = [d.power_w(:,2),g.power_w];
        o = uwld_replay_ook_ldpc(power,d.frame0,seed,d.included,d.fps,d.input_w,q.code_rate,c);
        v = reference(reference.wave_seed==wave & reference.receive_seed==seed & abs(reference.noise_uA-sigma)<1e-12,:);
        assert(isequal([o.total_errors_ldpc(1),o.codeword_failures(1),o.config.info_bits,o.config.codewords], ...
            [v.info_errors,v.failed_words,v.info_bits,v.words]));
        rows(end+1,:) = {wave,seed,sigma,nnz(d.included),nnz(g.included), ...
            1e6*min(g.power_w(g.included)),o.total_errors_ldpc(1),o.total_errors_ldpc(2), ...
            o.config.info_bits,o.codeword_failures(1),o.codeword_failures(2),o.config.codewords}; %#ok<AGROW>
    end
    fprintf('PASS wave %d, %.2g uA, three paired receiving seeds\n',wave,sigma);
end
t = cell2table(rows,'VariableNames',{'wave_seed','receive_seed','noise_uA','paired_frames', ...
    'protected_frames','min_protected_uW','baseline_errors','protected_errors','info_bits', ...
    'baseline_failed','protected_failed','words'});
writetable(t,fullfile(out,sprintf('配对验收_%d.csv',wave)));
fprintf('PASS %d protected receiver production rows saved\n',height(t));
end

function verify_gui(runs,out)
root = fileparts(fileparts(out));
older = dir(fullfile(root,'结果','UWLD_20261125_195750*'));
assert(isscalar(older));
oldRuns = uwld_load_results(fullfile(older.folder,older.name));
old = uwld_receiver_session(oldRuns{1},1,"medium");
assert(nnz(old.included)==96 && old.ook.total_payload_bits==3827712);
assert(isequal(old.ook.total_errors(:),[1565384;1555405;1569290]));
fprintf('PASS historical legacy receiver exact counts\n');
session = uwld_receiver_session(runs{1},1,"medium",IncludeProtected=true);
assert(nnz(session.included)==69 && nnz(session.protected.included)==98);
f = uwld_receiver_replay('off',struct('runs',{runs},'folder',"", ...
    'run_index',1,'seed_index',1,'dose',"medium",'frame',83));
cleanup = onCleanup(@()delete(f)); %#ok<NASGU>
method = widget(f,'uwld_replay_method');
assert(method.Value==4 && any(string(method.Items)=="滤波保护"));
radius = widget(f,'uwld_replay_radius');
sessionRadius = find(abs(session.radii_m-.003)<1e-12);
radius.Value = sessionRadius;
radius.ValueChangedFcn(radius,[]);
frame = widget(f,'uwld_replay_frame');
assert(frame.Value==83);
tableGui = widget(f,'uwld_replay_stats');
assert(size(tableGui.Data,1)==4 && abs(str2double(tableGui.Data{4,2})- ...
    session.protected.power_w(83,1,sessionRadius)*1e6)<.00051);
method.Value = 2;
method.ValueChangedFcn(method,[]);
assert(any(find(session.included)==frame.Value));
method.Value = 4;
method.ValueChangedFcn(method,[]);
assert(frame.Limits(2)==100);
noise = widget(f,'uwld_replay_noise');
noise.Value = 2;
noise.ValueChangedFcn(noise,[]);
ldpcTab = widget(f,'uwld_replay_ldpc_tab');
ldpcTab.Parent.SelectedTab = ldpcTab;
button = widget(f,'uwld_replay_ldpc_run');
assert(strcmp(button.Enable,'on'));
button.ButtonPushedFcn(button,[]);
ldpc = widget(f,'uwld_replay_ldpc_stats');
status = widget(f,'uwld_replay_ldpc_status');
assert(strcmp(ldpc.Data{4,2},'100%') && contains(status.Text,'全部码字含误码'));
assert(contains(status.Text,'98 个滤波保护有效帧'));
drawnow;
exportapp(f,fullfile(out,'滤波保护与译码状态.png'));
fprintf('PASS R2025a actual GUI, protected default, method switch and 100 percent word error status\n');
end

function o = widget(f,tag)
o = findall(f,'Tag',tag);
assert(isscalar(o),'Expected one UI control %s',tag);
end
