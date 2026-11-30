function verify_current_case_ldpc()
root = 'E:/UWLD';
addpath(root,'-begin');
addpath(fullfile(root,'研究'),'-begin');
d = dir(fullfile(root,'结果','UWLD_20261125_195750*'));
caseFolder = fullfile(d(1).folder,d(1).name);
runs = uwld_load_results(string(caseFolder));
s = uwld_receiver_session(runs{1},1,"medium");
assert(nnz(s.included)==96 && s.ook.total_payload_bits==3827712);
assert(isequal(s.ook.total_errors(:),[1565384;1555405;1569290]));
fig = uwld_app('off');
cleanup = onCleanup(@() delete(fig));
quick = {'grid',96;'frames',5;'layers',20;'scattering',0;'responsivity_a_w',0.44;'coupling',0.67;'decision_noise_rms_a',0.40};
for k=1:size(quick,1)
    widget=findall(fig,'Tag',['uwld_param_' quick{k,1}]);
    widget.Value=quick{k,2};
    if ~isempty(widget.ValueChangedFcn), feval(widget.ValueChangedFcn,widget,[]); end
end
button=findall(fig,'Tag','uwld_start');
feval(button.ButtonPushedFcn,button,[]);
views=findall(fig,'Tag','uwld_result_views');
views.SelectedTab=findall(views,'Tag','uwld_result_receiver');
feval(views.SelectionChangedFcn,views,[]);
actual = findall(fig,'Tag','uwld_replay_status');
assert(contains(actual.Text,'0.44 A/W') && contains(actual.Text,'0.67') && contains(actual.Text,'0.4 µA'));
p = uwld_defaults();
p.turbulence = false; p.mie = false; p.frames=5; p.grid=96;
baseline = uwld_run(p);
p.responsivity_a_w=.44; p.coupling=.67; p.decision_noise_rms_a=.4e-6;
modified = uwld_run(p);
assert(isequaln(baseline.waves,modified.waves) && isequaln(baseline.scattering,modified.scattering));
isolated = tempname;
mkdir(isolated);
cleanupFixture = onCleanup(@() rmdir(isolated,'s'));
output = uwld_export(modified,isolated);
reloaded = uwld_load_results(string(output));
sNew = uwld_receiver_session(reloaded{1},1,"medium");
assert(sNew.ook.config.responsivity_a_w==.44 && sNew.ook.config.coupling==.67 && sNew.ook.config.decision_noise_rms_a==.4e-6);

delete(views.SelectedTab.Children);
views.SelectedTab=findall(views,'Tag','uwld_result_overview');
feval(views.SelectionChangedFcn,views,[]);
views.SelectedTab=findall(views,'Tag','uwld_result_receiver');
view = uwld_receiver_replay(views.SelectedTab,struct('runs',{runs},'folder',string(caseFolder), ...
    'run_index',1,'seed_index',1,'dose','medium','frame',50));
% The view uses the same embedded constructor as the application.
method=findall(view,'Tag','uwld_replay_method');
radius=findall(view,'Tag','uwld_replay_radius');
method.Value=2; feval(method.ValueChangedFcn,method,[]);
assert(radius.Value==1);
noise=findall(view,'Tag','uwld_replay_noise');
noise.Value=.4; feval(noise.ValueChangedFcn,noise,[]);
ref = uwld_replay_ook_ldpc(s.power_w(:,2,1),s.frame0,s.seed,s.included,s.fps,s.input_w,'1/2',struct('decision_noise_rms_a',.4e-6));
assert(ref.config.codewords==59);
ldpcTab=findall(view,'Tag','uwld_replay_ldpc_tab');
ldpcTab.Parent.SelectedTab=ldpcTab;
run=findall(view,'Tag','uwld_replay_ldpc_run');
assert(strcmp(run.Enable,'on'));
feval(run.ButtonPushedFcn,run,[]);
table=findall(view,'Tag','uwld_replay_ldpc_stats');
assert(strcmp(table.Data{2,3},sprintf('%d / %d',ref.total_errors_uncoded,ref.config.coded_bits)));
assert(strcmp(table.Data{3,3},sprintf('%d / %d',ref.total_errors_ldpc,ref.config.info_bits)));
assert(strcmp(table.Data{4,3},sprintf('%d / 59',ref.codeword_failures)));
fprintf('LDPC_GUI_MATCH %s | %s | %s\n',table.Data{2:4,3});
drawnow;
exportapp(fig,fullfile(root,'结果','界面视觉验收_20261127','08_动态案例LDPC.png'));
method.Value=1; feval(method.ValueChangedFcn,method,[]);
assert(isempty(table.Data));
method.Value=2; feval(method.ValueChangedFcn,method,[]);
assert(strcmp(table.Data{4,3},sprintf('%d / 59',ref.codeword_failures)));
noise.Value=.5; feval(noise.ValueChangedFcn,noise,[]);
assert(isempty(table.Data));
fprintf('CURRENT_CASE_LDPC_PASS\n');
end

