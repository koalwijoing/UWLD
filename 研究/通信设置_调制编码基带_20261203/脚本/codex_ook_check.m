function codex_ook_check(root,outdir)
% CODEX 未提交改动中“大算例按需计算 OOK”的路径：100 Mb/s 时载入接收回放不自动算 OOK，
% 统计表显示“—”并出现「计算 OOK」按钮；按下后统计表与直接调用 uwld_replay_ook 的结果相同，按钮隐藏。
% 小算例（1 Mb/s）载入时照常自动算 OOK。
if nargin<1, root = 'E:/UWLD'; end
if nargin<2, outdir = fileparts(mfilename('fullpath')); end
addpath(root,'-begin');
ok = true;
for rate = [1e6 100e6]
    p = uwld_defaults();
    p.grid = 96; p.frames = 4; p.layers = 20; p.packets = 2048; p.directions = 8; p.bit_rate = rate;
    r = uwld_run(p);
    if iscell(r), r = r{1}; end
    fig = uifigure('Visible','off','Position',[60 60 1456 880]);
    host = uigridlayout(fig,[1 1],'Padding',[0 0 0 0]);
    tab = uitab(uitabgroup(host),'Title','接收波形回放');
    uwld_receiver_replay(tab,struct('runs',{{r}},'folder',"",'run_index',1,'seed_index',1, ...
        'dose','medium','frame',3));
    drawnow;
    button = findall(fig,'Tag','uwld_replay_ook_run');
    stats = findall(fig,'Tag','uwld_replay_stats');
    before = stats.Data;
    lazy = strcmp(button.Visible,'on');
    fprintf('OOK %g Mb/s: button visible %d, BER column "%s"\n',rate/1e6,lazy,before{1,5});
    if rate==1e6
        ok = ok && ~lazy && ~strcmp(before{1,5},'—');
    else
        ok = ok && lazy && strcmp(before{1,5},'—');
        tic; feval(button.ButtonPushedFcn,button,[]); el = toc;
        after = stats.Data;
        s = uwld_receiver_session(r,1,"medium",IncludeProtected=true);
        fprintf('OOK 100 Mb/s after button (%.1f s): button visible %s, BER column "%s" / direct %.4g\n', ...
            el,button.Visible,after{1,5},s.ook.total_ber(1,1));
        ok = ok && strcmp(button.Visible,'off') && strcmp(after{1,5},sprintf('%.4g',s.ook.total_ber(1,1)));
        exportapp(fig,fullfile(outdir,'接收回放_按需计算OOK.png'));
    end
    delete(fig);
end
fprintf('CODEX_OOK %s\n',string(ok));
end
