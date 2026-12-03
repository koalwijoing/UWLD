addpath('E:/UWLD','-begin');
for f = ["uwld_link_settings.m","uwld_modem_format.m","uwld_imdd_waveform.m","uwld_modem_replay.m", ...
        "uwld_replay_modem.m","uwld_receiver_replay.m","uwld_research_panel.m","uwld_app.m", ...
        "uwld_parameter_help.m","uwld_parameter_equations.m","uwld_defaults.m","uwld_run.m"]
    info = checkcode(fullfile('E:/UWLD',f),'-id');
    fprintf('LINT %s %d\n',f,numel(info));
    for k = 1:numel(info), fprintf('LINT   %d %s: %s\n',info(k).line,info(k).id,info(k).message); end
end
h = uwld_parameter_help();
fprintf('HELP %d keys, unique %d, with formula %d\n',height(h),numel(unique(h.key)),nnz(strlength(h.latex)>0));
fprintf('LINT_DONE\n');
