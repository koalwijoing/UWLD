function uwld_research_panel(parent,get_state,get_config)
% 独立研究操作共用结果选择，正常仿真仍从主界面运行。
C = uwld_ui_theme();
layout = uigridlayout(parent,[1 2],'ColumnWidth',{285,'1x'},'Padding',[12 10 12 10]);
left = uigridlayout(layout,[11 1],'RowHeight',[repmat({32},1,11)], ...
    'BackgroundColor',C.panel,'Padding',[6 8 6 8]);
right = uigridlayout(layout,[2 1],'RowHeight',{112,'1x'},'Padding',[0 0 0 0]);
notes = uitextarea(right,'Editable','off','Value', ...
    {'研究工具使用「光斑与功率」页最近选择的工况和种子。'});
view = uitable(right,'Tag','uwld_research_table');
buttons = gobjects(0);
cancelled = false;
modulation = uidropdown(left,'Items',{'OOK','2-PPM'},'Tag','uwld_cir_modulation');
radius = uidropdown(left,'Items',{'主接收孔径','对照接收孔径'},'ItemsData',[1 2]);
add_button('静态时延与链路误码',@run_cir,'uwld_cir_run');
add_button('跟踪与重捕基线对照',@run_tracking,'uwld_guarded_compare');
add_button('导出模拟光斑数据集',@export_dataset,'uwld_make_dataset');
add_button('载入真实视频或记录',@read_measurement,'uwld_read_measurement');
add_button('对照两个仿真记录',@compare_cases,'uwld_compare_cases');
add_button('运行或续跑完整仿真批次',@run_batch,'uwld_batch_cases');
stop = uibutton(left,'Text','停止批次','Enable','off','ButtonPushedFcn',@stop_batch);
uilabel(left,'Text','CIR 采用居中固定圆孔','FontColor',C.mute);
uilabel(left,'Text','通信速率来自案例接收端配置','FontColor',C.mute);

    function add_button(caption,callback,tag)
        b = uibutton(left,'Text',caption,'ButtonPushedFcn',callback,'Tag',tag);
        buttons(end+1) = b;
    end

    function [r,s,state] = selected()
        state = get_state();
        assert(~isempty(state.runs),'请运行仿真或载入结果。');
        r = state.runs{state.run_index};
        s = state.seed_index;
    end

    function run_cir(~,~)
        try
            [r,~] = selected();
            c = uwld_receiver_settings(r.parameters);
            x = uwld_cir_replay(r,radius.Value,string(modulation.Value),c.bit_rate);
            data = array2table([(0:numel(x.tap_power_w)-1)',x.tap_power_w*1e9], ...
                'VariableNames',{'slot_delay','power_nw'});
            present(data,{'时延（时隙）','抽头功率（nW）'});
            notes.Value = {sprintf('%s · %.4g Mb/s · %.4g mm 半径 · BER %.4g (%d/%d)', ...
                x.modulation,x.bit_rate_bps/1e6,x.radius_m*1e3,x.ber,x.bit_errors,x.bit_count), ...
                sprintf('RMS 时延 %.4g ps · 散射命中 %d · 散射功率 %.4g nW', ...
                1e12*x.rms_delay_s,x.scatter_arrivals,1e9*x.scattered_w),x.scope};
        catch err, show_error(err); end
    end

    function run_tracking(~,~)
        try
            [r,s] = selected();
            x = uwld_compare_tracking(r,s);
            data = x.summary;
            original = ["fixed","previous","velocity","uwld_guarded_tracker"];
            labels = ["固定光轴","沿用上一帧","匀速预测","门控跟踪"];
            for j = 1:numel(original)
                data.method(data.method==original(j)) = labels(j);
            end
            data.radius_m = round(1e3*data.radius_m,4);
            data.mean_power_w = round(1e6*data.mean_power_w,4);
            data.pointing_rms_m = round(1e6*data.pointing_rms_m,2);
            present(data,{'方法','孔径半径（mm）','共同有效帧','平均功率（µW）', ...
                '指向 RMS（µm）','误码数','BER'});
            notes.Value = {'固定光轴、上一帧、匀速预测、带门控的因果跟踪。', ...
                '接收功率和模拟 OOK 在共同有效帧上比较。点位误差用物理光场质心作参考。'};
        catch err, show_error(err); end
    end

    function export_dataset(~,~)
        try
            [~,~,state] = selected();
            dest = uigetdir(pwd,'选择数据集输出位置');
            if isequal(dest,0), return; end
            out = uwld_export_dataset(state.runs,string(dest));
            present(readtable(fullfile(out,'种子划分.csv')),{'波动种子','数据集划分'});
            notes.Value = {'已导出相机帧、无噪光斑、双孔径功率、质心和模拟能量掩码。',char(out)};
        catch err, show_error(err); end
    end

    function read_measurement(~,~)
        try
            folder = uigetdir(pwd,'选择相机、功率或已同步比特的资料目录');
            if isequal(folder,0), return; end
            calls = uwld_import_measurement(string(folder));
            if ~isempty(calls.camera)
                present(calls.camera,{'帧号','时间（s）','列坐标（px）','行坐标（px）','检出'});
            elseif ~isempty(calls.power)
                present(calls.power(:,{'time_s','power_w'}),{'时间（s）','功率（W）'});
            else
                present(calls.bits(:,{'tx_bit','rx_bit'}),{'发射比特','接收比特'});
            end
            notes.Value = {sprintf('相机 %d 帧 · 功率 %d 条 · 已同步的比特对 %d 组', ...
                height(calls.camera),height(calls.power),calls.bit_count)};
            if calls.bit_count>0
                notes.Value(end+1) = {sprintf('实测 BER %.4g (%d/%d)', ...
                    calls.ber,calls.errors,calls.bit_count)};
            end
            if ~isempty(calls.power)
                try
                    f = uwld_fit_malaga(calls.power.power_w,16,true);
                    notes.Value(end+1) = {sprintf('实测功率 KS 距离 · Málaga %.4g · 对数正态 %.4g', ...
                        f.ks_malaga,f.ks_lognormal)};
                catch err
                    if ~startsWith(err.identifier,'UWLD:Malaga'), rethrow(err); end
                    notes.Value(end+1) = {err.message};
                end
            end
        catch err, show_error(err); end
    end

    function compare_cases(~,~)
        try
            [a,~] = selected();
            path = uigetdir(pwd,'选择要对照的导出结果目录');
            if isequal(path,0), return; end
            restored = uwld_load_results(string(path));
            b = restored{1};
            fields = ["distance_m","waist_m","absorption","scattering","chi_t","epsilon", ...
                "anisotropy_ratio","eddy_tilt_deg","eddy_azimuth_deg","spectral_cell_sampling", ...
                "spectrum_normalization","main_radius_m","bit_rate","noise_model"];
            defaults = uwld_defaults();
            values = strings(numel(fields),2);
            for j = 1:numel(fields)
                key = fields(j);
                values(j,:) = [string(parameter(a,key)),string(parameter(b,key))];
            end
            data = table(fields.',values(:,1),values(:,2),values(:,1)~=values(:,2), ...
                'VariableNames',{'parameter','current','comparison','different'});
            present(data,{'参数','当前结果','载入案例','有差异'});
            notes.Value = {sprintf('主孔径种子均值 %.5g / %.5g µW · 当前 / 载入首工况', ...
                1e6*main_power(a),1e6*main_power(b)), ...
                sprintf('两案例是否有计算源码指纹记录 %d / %d', ...
                isfield(a,'source_version'),isfield(b,'source_version'))};
        catch err, show_error(err); end

        function value = parameter(r,key)
            value = defaults.(key);
            if isfield(r.parameters,key), value = r.parameters.(key); end
        end
    end

    function run_batch(~,~)
        [name,path] = uigetfile('*.json','选择包含工况结构体数组的 JSON');
        if isequal(name,0), return; end
        dest = uigetdir(pwd,'选择批次目录，续跑时选同一个目录');
        if isequal(dest,0), return; end
        cancelled = false;
        set(buttons,'Enable','off'); stop.Enable = 'on';
        cleanup = onCleanup(@finish_batch); %#ok<NASGU>
        try
            cases = jsondecode(fileread(fullfile(path,name)));
            if isstruct(cases) && isscalar(cases) && isfield(cases,'scenarios'), cases = cases.scenarios; end
            if isstruct(cases) && isscalar(cases) && isfield(cases,'matrix')
                cases = expand_matrix(cases.matrix);
            end
            if iscell(cases)
                per_case = cellfun(@fieldnames,cases(:),'UniformOutput',false);
                keys = unique(vertcat(per_case{:}));
                united = repmat(cell2struct(cell(size(keys)),keys),size(cases));
                for j = 1:numel(cases)
                    actual = fieldnames(cases{j});
                    for k = 1:numel(actual), united(j).(actual{k}) = cases{j}.(actual{k}); end
                end
                cases = united;
            end
            data = uwld_batch_run(get_config(),cases,string(dest),@report);
            present(data,{'工况','距离（m）','吸收（m⁻¹）','散射（m⁻¹）','温度耗散率', ...
                '半径（m）','波动种子数','均值（W）','95% 区间半宽（W）','结果目录'});
            notes.Value = {'批量仿真完成。置信区间按独立波动种子计算。',dest};
        catch err, show_error(err); end
    end

    function report(f,message)
        notes.Value = {sprintf('%.1f%% · %s',100*f,message)};
        drawnow limitrate
        if cancelled, error('UWLD:BatchStop','已停止，完整工况可以在相同目录续跑。'); end
    end
    function stop_batch(~,~), cancelled = true; end
    function finish_batch(), set(buttons,'Enable','on'); stop.Enable='off'; end
    function show_error(err), notes.Value = {err.message}; end
    function present(data,columns)
        view.Data = data;
        view.ColumnName = columns;
    end
end

function w = main_power(r)
w = mean(cellfun(@(s) s.mean_w(1),r.series));
end

function cases = expand_matrix(input)
distances = input.distances_m(:);
water = input.water_ab;
strengths = input.chi_t(:);
validateattributes(water,{'numeric'},{'nonempty','finite','nonnegative','ncols',2});
[a,b,c] = ndgrid(distances,1:size(water,1),strengths);
cases = struct('distance_m',num2cell(a(:)),'absorption',num2cell(water(b(:),1)), ...
    'scattering',num2cell(water(b(:),2)),'chi_t',num2cell(c(:)));
end
