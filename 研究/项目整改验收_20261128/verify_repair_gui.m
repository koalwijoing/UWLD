function verify_repair_gui
out=fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(out)),'-begin');
fig=uwld_app('off');
release=onCleanup(@() delete(fig)); %#ok<NASGU>
widget=@(tag) findall(fig,'Tag',tag);
settings = {'grid',96;'frames',24;'layers',20;'mie',false;'anisotropy_ratio',2; ...
    'spectrum_normalization','volume';'spectral_cell_sampling','area'; ...
    'source_x_m',.05;'noise_model','physical';'bit_rate',.4;'pilot_bits',64};
for j=1:size(settings,1), set(widget(['uwld_param_' settings{j,1}]),'Value',settings{j,2}); end
go=widget('uwld_start'); go.ButtonPushedFcn(go,[]);
assert(strcmp(widget('uwld_status').Text,'仿真已完成'));
nav=widget('uwld_nav_analysis'); nav.ButtonPushedFcn(nav,[]);
tab=findall(fig,'Type','uitab','Title','Málaga 拟合');
tab.Parent.SelectedTab=tab;
f=widget('uwld_fit_malaga');
f.ButtonPushedFcn(f,[]);
assert(any(contains(string(widget('uwld_malaga_summary').Value),'在当前范围下不适用')));
sync=widget('uwld_turb_sync'); sync.ButtonPushedFcn(sync,[]);
tab=findall(fig,'Type','uitab','Title','研究工具');
tab.Parent.SelectedTab=tab;
button=widget('uwld_cir_run'); button.ButtonPushedFcn(button,[]);
assert(height(widget('uwld_research_table').Data)>=1);
button=widget('uwld_guarded_compare'); button.ButtonPushedFcn(button,[]);
assert(height(widget('uwld_research_table').Data)==8);
drawnow
exportapp(fig,fullfile(out,'研究工具验收.png'));
fprintf('PASS current R2025a GUI · volume / area / pointing · weak Málaga guard · CIR and guarded tracking\n');
end
