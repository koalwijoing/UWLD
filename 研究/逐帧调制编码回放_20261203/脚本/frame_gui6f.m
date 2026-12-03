function frame_gui6f(root)
% G3 独立窗口（未载入案例时读 6F 示例归档，无散射到达记录）：调制与编码页签按零时延信道计算，
% 表格与直接调用 uwld_replay_modem 的结果逐格相同。
if nargin<1, root = 'E:/UWLD'; end
addpath(root,'-begin');
f = uwld_receiver_replay('off');
closer = onCleanup(@() delete(f));
t = @(name) findall(f,'Tag',['uwld_replay_' name]);
set_value(t('modem_modulation'),'8-PAM'); set_value(t('modem_fec'),'Turbo'); set_value(t('modem_blocks'),2);
tic; press(t('modem_run')); el = toc;
table = t('modem_stats'); status = t('modem_status');
fprintf('G3 6F archive 8-PAM/Turbo, 2 blocks: %.1f s, status "%s"\n',el,status.Text);
disp(table.Data);
s = uwld_receiver_session(6,638004,"medium",IncludeProtected=true);
rec = s.ook.config;
seed = mod(671281+s.seed,2^32);
a = 1;
o1 = uwld_replay_modem(s.power_w(:,:,a),zeros(size(s.power_w(:,:,a))),s.frame0,seed,s.included,s.fps, ...
    s.input_w,rec,"8-PAM","Turbo",rec.bit_rate,2);
o2 = uwld_replay_modem(s.protected.power_w(:,:,a),zeros(size(s.protected.power_w(:,:,a))),s.frame0,seed, ...
    s.protected.included,s.fps,s.input_w,rec,"8-PAM","Turbo",rec.bit_rate,2);
names = {'固定在光轴','沿用上一帧','匀速预测','滤波保护'};
expected = cell(4,5);
for j = 1:4
    o = o1; idx = j;
    if j==4, o = o2; idx = 1; end
    expected(j,:) = {names{j},sprintf('%d',o.frame_count(idx)),sprintf('%.3g',o.coded_ber(idx)), ...
        sprintf('%.3g',o.ber(idx)),sprintf('%d / %d',o.total_block_errors(idx),o.block_count(idx))};
end
same = isequal(table.Data,expected);
fprintf('G3 table equals direct call with zero-delay channel: %d; scope zero delay %d\n',same, ...
    contains(string(status.Tooltip),'散射光也按零时延'));
ok = same && contains(string(status.Tooltip),'散射光也按零时延');
fprintf('FRAME_GUI6F %s\n',pass(ok));
end

function set_value(widget,value)
widget.Value = value;
if ~isempty(widget.ValueChangedFcn)
    feval(widget.ValueChangedFcn,widget,struct('Value',value,'PreviousValue',[]));
end
end

function press(b)
feval(b.ButtonPushedFcn,b,[]);
end

function s = pass(ok)
s = 'FAIL';
if ok, s = 'PASS'; end
end
