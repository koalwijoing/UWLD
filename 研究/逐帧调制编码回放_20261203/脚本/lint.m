% Static code check of the new and changed files.
addpath('E:/UWLD','-begin');
files = ["uwld_replay_modem.m","uwld_replay_channel.m","uwld_receiver_replay.m"];
for f = files
    info = checkcode(fullfile('E:/UWLD',f),'-id');
    fprintf('LINT %s %d messages\n',f,numel(info));
    for k = 1:numel(info)
        fprintf('LINT   line %d %s: %s\n',info(k).line,info(k).id,info(k).message);
    end
end
fprintf('LINT_DONE\n');
