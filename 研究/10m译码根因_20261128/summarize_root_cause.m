function summarize_root_cause
out = fileparts(mfilename('fullpath'));
q = jsondecode(fileread(fullfile(out,'根因实验协议.json')));
f = read_wave(out,q.wave_seeds,'逐帧根因');
w = read_wave(out,q.wave_seeds,'码字根因');
t = read_wave(out,q.wave_seeds,'译码根因');
assert(height(t)==numel(q.wave_seeds)*numel(q.noise_uA)*numel(q.branches));
assert(height(f)==300 && nnz(f.included)==244 && nnz(f.deep)==4);
keys = {'wave_seed','receive_seed','noise_uA','branch'};
[G,a] = findgroups(w(:,keys));
a.errors = splitapply(@sum,w.info_errors,G);
a.pre_errors = splitapply(@sum,w.pre_errors,G);
a.failed = splitapply(@nnz,w.info_errors,G);
a.words = splitapply(@numel,w.word,G);
a = sortrows(a,keys);
s = sortrows(t,keys);
assert(isequal(a(:,keys),s(:,keys)));
assert(isequal(a.errors,s.info_errors) && isequal(a.pre_errors,s.pre_errors) && ...
    isequal(a.failed,s.failed_words) && isequal(a.words,s.words));
[g,z] = findgroups(t(:,{'noise_uA','branch'}));
for k = ["info_errors","info_bits","failed_words","words","pre_errors","coded_bits"]
    z.(k) = splitapply(@sum,t.(k),g);
end
z.info_ber = z.info_errors./z.info_bits;
z.word_error_rate = z.failed_words./z.words;
z.pre_ber = z.pre_errors./z.coded_bits;
base = w(w.branch=="camera_previous",:);
fixed = w(w.branch=="restore_deep_only",:);
id = {'wave_seed','receive_seed','noise_uA','word'};
base = sortrows(base,id);
fixed = sortrows(fixed,id);
assert(isequal(base(:,id),fixed(:,id)));
touched = base.bits_in_original_deep_frames>0;
assert(all(base.info_errors(~touched)==fixed.info_errors(~touched)) && ...
    all(base.pre_errors(~touched)==fixed.pre_errors(~touched)), ...
    'Changing only deep frames also changed an unrelated codeword');
compare = base(:,[id {'first_frame0','last_frame0','bits_in_original_deep_frames'}]);
compare.original_info_errors = base.info_errors;
compare.repaired_info_errors = fixed.info_errors;
compare.original_pre_errors = base.pre_errors;
compare.repaired_pre_errors = fixed.pre_errors;
writetable(compare,fullfile(out,'深衰落与码字对应.csv'));
writetable(z,fullfile(out,'根因汇总.csv'));
writetable(t,fullfile(out,'逐光场译码根因.csv'));
writetable(f(logical(f.deep),:),fullfile(out,'四个深衰落帧.csv'));
writetable(w,fullfile(out,'逐码字根因.csv'));
fig = figure('Visible','off','Color','w','Position',[50 50 1260 460]);
tile = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
ax = nexttile(tile);
caseData = f(logical(f.deep),:);
ch = categorical(compose('%d · %d',caseData.wave_seed,caseData.frame0));
ch = reordercats(ch,cellstr(compose('%d · %d',caseData.wave_seed,caseData.frame0)));
bar(ax,ch,[caseData.camera_previous,caseData.noiseless_camera_previous,caseData.truth_current],.72);
xlabel(ax,'波动种子 · 帧序号（从 0 起）');
ylabel(ax,'孔径功率 (µW)');
title(ax,'四个深衰落帧的功率恢复');
legend(ax,{'原相机指令','关闭相机噪声，保留延迟','当前真实质心'},'Location','southeast');
grid(ax,'on'); ylim(ax,[0,4.8]);
set(ax,'FontName','Microsoft YaHei','FontSize',10);
ax = nexttile(tile);
displays = ["camera_previous","noiseless_camera_previous","truth_current","constant_exact_receiver"];
names = {'原相机指令','关闭相机噪声，保留延迟','当前真实质心','恒功率且已知接收电平'};
matrix = NaN(numel(q.noise_uA),numel(displays));
for k=1:numel(displays)
    a = sortrows(z(z.branch==displays(k),:),'noise_uA');
    matrix(:,k) = 100*a.word_error_rate;
end
bar(ax,matrix,.8);
xticks(ax,1:numel(q.noise_uA));
xticklabels(ax,compose('%.2f',q.noise_uA));
xlabel(ax,'判决噪声 RMS (µA)');
ylabel(ax,'含误码码字 (%)');
title(ax,'改变光斑定位与已知接收电平后的译码');
legend(ax,names,'Location','northwest');
grid(ax,'on'); ylim(ax,[0,110]);
set(ax,'FontName','Microsoft YaHei','FontSize',10);
exportgraphics(fig,fullfile(out,'10m深衰落与译码根因.png'),'Resolution',170);
close(fig);
fprintf('PASS optics, %d arms and %d codeword rows verified; unchanged non-overlapping words\n',height(t),height(w));
end

function t = read_wave(out,seeds,name)
parts = cell(numel(seeds),1);
for k = 1:numel(seeds)
    parts{k} = readtable(fullfile(out,sprintf('%s_%d.csv',name,seeds(k))),'TextType','string');
    assert(all(parts{k}.wave_seed==seeds(k)));
end
t = vertcat(parts{:});
end
