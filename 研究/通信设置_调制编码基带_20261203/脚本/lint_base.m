% Same lint on the before-change copies, to separate existing messages from new ones.
b = 'C:/Users/qq226/AppData/Local/Temp/aud/link/base';
for f = ["uwld_research_panel.m","uwld_app.m","uwld_run.m","uwld_receiver_replay.m"]
    info = checkcode(fullfile(b,f),'-id');
    fprintf('BASE %s %d: %s\n',f,numel(info),strjoin(string({info.id}),' '));
end
