function uwld_research_panel(parent,get_state,get_config)
% 独立研究操作共用结果选择，正常仿真仍从主界面运行。
C = uwld_ui_theme();
% 子页组放在 1×1 网格中才能铺满父页；直接放在 uitab 中时只有默认的 250 像素见方。
host = uigridlayout(parent,[1 1],'Padding',[0 0 0 0],'BackgroundColor',C.panel);
pages = uitabgroup(host,'Tag','uwld_research_pages');
existing = uitab(pages,'Title','案例研究');
modem = uitab(pages,'Title','调制与编码','Tag','uwld_modem_tab');
refresh_modem = modem_page(modem,get_state,C);
pages.SelectionChangedFcn = @select_page;
layout = uigridlayout(existing,[1 2],'ColumnWidth',{285,'1x'},'Padding',[12 10 12 10]);
left = uigridlayout(layout,[12 2],'ColumnWidth',{52,'1x'}, ...
    'RowHeight',{22,30,30,32,6,22,32,32,32,32,32,32},'RowSpacing',6, ...
    'Scrollable','on','BackgroundColor',C.panel,'Padding',[6 8 6 8]);
right = uigridlayout(layout,[2 1],'RowHeight',{112,'1x'},'Padding',[0 0 0 0]);
notes = uitextarea(right,'Editable','off','Value', ...
    {'这些工具使用「仿真结果 → 光斑与功率」中选定的结果和种子。'});
view = uitable(right,'Tag','uwld_research_table');
buttons = gobjects(0);
cancelled = false;
heading(1,'静态信道与误码');
modulation = labeled(2,'调制',uidropdown(left,'Items',{'OOK','2-PPM'},'Tag','uwld_cir_modulation'));
radius = labeled(3,'孔径',uidropdown(left,'Items',{'主接收孔径','对照接收孔径'},'ItemsData',[1 2]));
add_button(4,'计算静态时延与误码',@run_cir,'uwld_cir_run');
buttons(end).Tooltip = '用居中固定圆孔的静态信道计算时延抽头和误码。通信速率取自案例的接收端设置。';
heading(6,'跟踪、数据集与批次');
add_button(7,'跟踪与重捕基线对照',@run_tracking,'uwld_guarded_compare');
add_button(8,'导出模拟光斑数据集',@export_dataset,'uwld_make_dataset');
add_button(9,'载入真实视频或记录',@read_measurement,'uwld_read_measurement');
add_button(10,'对照两个仿真记录',@compare_cases,'uwld_compare_cases');
add_button(11,'运行或续跑仿真批次',@run_batch,'uwld_batch_cases');
stop = uibutton(left,'Text','停止批次','Enable','off','ButtonPushedFcn',@stop_batch, ...
    'BackgroundColor',C.white,'FontColor',C.err);
stop.Layout.Row = 12; stop.Layout.Column = [1 2];

    function heading(row,text)
        h = uilabel(left,'Text',text,'FontWeight','bold','FontColor',C.text);
        h.Layout.Row = row; h.Layout.Column = [1 2];
    end

    function w = labeled(row,text,w)
        caption = uilabel(left,'Text',text,'FontColor',C.mute);
        caption.Layout.Row = row; caption.Layout.Column = 1;
        w.Layout.Row = row; w.Layout.Column = 2;
    end

    function add_button(row,caption,callback,tag)
        b = uibutton(left,'Text',caption,'ButtonPushedFcn',callback,'Tag',tag, ...
            'BackgroundColor',C.white,'FontColor',C.accent);
        b.Layout.Row = row; b.Layout.Column = [1 2];
        buttons(end+1) = b;
    end

    function select_page(~,event)
        if event.NewValue == modem, refresh_modem(); end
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

function refresh = modem_page(parent,get_state,C)
% 用当前案例的静态居中孔径 CIR 重放数字波形，保留独立的仿真与噪声设定。
refresh = @refresh_case;
previous_case_rate = NaN;
previous_case_link = "";
layout = uigridlayout(parent,[1 2],'ColumnWidth',{300,'1x'}, ...
    'Padding',[12 10 12 10],'BackgroundColor',C.panel);
form = uigridlayout(layout,[8 2],'ColumnWidth',{88,'1x'}, ...
    'RowHeight',{30,31,31,31,31,31,31,38},'Scrollable','on', ...
    'Padding',[7 6 7 6],'RowSpacing',7,'BackgroundColor',C.panel);
heading = uilabel(form,'Text','调制与纠错编码','FontWeight','bold','FontColor',C.text);
heading.Layout.Column = [1 2];
uilabel(form,'Text','调制方式');
mode = uidropdown(form,'Items',{'OOK','4-PAM','8-PAM','2-PPM','4-PPM','8-PPM','16-PPM', ...
    'DCO-OFDM（4-QAM）','DCO-OFDM（16-QAM）'},'ItemsData',{'OOK','4-PAM','8-PAM','2-PPM', ...
    '4-PPM','8-PPM','16-PPM','DCO-OFDM','DCO-OFDM-16QAM'},'Tag','uwld_modem_modulation', ...
    'Tooltip',['初值取自「仿真设置 → 通信与噪声」。各方式平均发射光功率相同。' ...
    'DCO-OFDM 用直流偏置形成可发射的非负光强，点数、循环前缀和偏置取自案例。']);
uilabel(form,'Text','纠错编码');
fec = uidropdown(form,'Items',{'未编码','RS(255,223)','Turbo 1/3','DVB-S2 LDPC 1/2'}, ...
    'ItemsData',{'None','RS','Turbo','LDPC'},'Tag','uwld_modem_fec', ...
    'Tooltip','初值取自「仿真设置 → 通信与噪声」。RS 为硬判决代数译码；Turbo 与 LDPC 为软判决迭代译码。');
uilabel(form,'Text','孔径半径');
radius = uidropdown(form,'Items',{'等待载入案例'},'Tag','uwld_modem_aperture', ...
    'DropDownOpeningFcn',@(~,~)refresh_case(),'Tooltip','从当前案例的实际孔径中选择。');
uilabel(form,'Text','净速率 (Mb/s)');
rate = uieditfield(form,'numeric','Value',1,'Limits',[0 Inf],'LowerLimitInclusive','off', ...
    'Tag','uwld_modem_rate','Tooltip','每秒传输的信息位数。可在回放前调整，初始值取自案例。');
uilabel(form,'Text','信息块数');
blocks = uieditfield(form,'numeric','Value',4,'Limits',[1 1000], ...
    'RoundFractionalValues','on','Tag','uwld_modem_blocks', ...
    'Tooltip',['每块信息位：未编码与 Turbo 1024、RS 1784、LDPC 32400。' ...
    '零误码时请结合实际统计位数解读。LDPC 每块译码约 30–80 ms。']);
uilabel(form,'Text','通信种子');
seed = uieditfield(form,'numeric','Value',671281,'Limits',[0 2^32-1], ...
    'RoundFractionalValues','on','ValueDisplayFormat','%.0f','Tag','uwld_modem_seed', ...
    'Tooltip','控制本次链路回放的信息位和接收机噪声。');
run = uibutton(form,'Text','运行调制与译码回放','Tag','uwld_modem_run', ...
    'BackgroundColor',C.accent,'FontColor',C.white,'FontWeight','bold','ButtonPushedFcn',@calculate, ...
    'Tooltip',['用静态居中孔径信道回放。逐帧衰落与对准误差下的误码在' ...
    '「仿真结果 → 接收波形回放 → 调制与编码」中计算。']);
run.Layout.Column = [1 2];

right = uigridlayout(layout,[4 1],'RowHeight',{88,102,'1x','1x'}, ...
    'Padding',[0 0 0 0],'RowSpacing',6,'BackgroundColor',C.white);
status = uitextarea(right,'Editable','off','Tag','uwld_modem_status', ...
    'Value',{'先运行物理仿真或载入含静态孔径数据的结果。'});
scores = uitable(right,'Tag','uwld_modem_errors','ColumnName', ...
    {'统计对象','错误数','统计总数','错误率'},'ColumnWidth',{'1x','1x','1x','1x'},'RowName',{});
tx = uiaxes(right,'Tag','uwld_modem_tx');
rx = uiaxes(right,'Tag','uwld_modem_rx');
title(tx,'发射光功率'); ylabel(tx,'功率 (mW)');
title(rx,'接收电流'); ylabel(rx,'电流 (µA)'); xlabel(rx,'块内时间 (µs)');

    function [r,ap] = refresh_case()
        r = [];
        ap = [];
        state = get_state();
        if isempty(state.runs)
            radius.ItemsData = [];
            radius.Items = {'等待载入案例'};
            previous_case_rate = NaN;
            previous_case_link = "";
            return
        end
        r = state.runs{state.run_index};
        radii = double(r.aperture_radii_m(:).');
        labels = cellstr(compose('%.6g mm',radii*1e3));
        if ~isequal(radius.ItemsData,radii)
            saved = radius.Value;
            radius.ItemsData = [];
            radius.Items = labels;
            radius.ItemsData = radii;
            if isnumeric(saved) && ismember(saved,radii)
                radius.Value = saved;
            elseif isfield(r.parameters,'main_radius_m') && ismember(r.parameters.main_radius_m,radii)
                radius.Value = r.parameters.main_radius_m;
            else
                radius.Value = radii(1);
            end
        end
        ap = find(radii==radius.Value,1);
        c = uwld_receiver_settings(r.parameters);
        if c.bit_rate~=previous_case_rate
            rate.Value = c.bit_rate/1e6;
            previous_case_rate = c.bit_rate;
        end
        % 调制与编码的初值取自案例；同一案例内在本页的改动保留。
        link = uwld_link_settings(r.parameters);
        key = link.modulation+"|"+link.fec;
        if key~=previous_case_link
            mode.Value = char(link.modulation);
            fec.Value = char(link.fec);
            previous_case_link = key;
        end
    end

    function calculate(~,~)
        run.Enable = 'off';
        cleanup = onCleanup(@()set(run,'Enable','on')); %#ok<NASGU>
        scores.Data = cell(0,4);
        cla(tx); cla(rx);
        try
            [r,ap] = refresh_case();
            assert(~isempty(r),'请运行物理仿真或载入结果，再选择接收孔径。');
            status.Value = {'正在生成信息位、传播光强波形并统计误码…'};
            drawnow limitrate nocallbacks
            x = uwld_modem_replay(r,ap,string(mode.Value),string(fec.Value), ...
                rate.Value*1e6,blocks.Value,seed.Value,Progress=@show_progress);
            count = @(v) sprintf('%d',v);
            share = @(v) sprintf('%.4g',v);
            scores.Data = {'译码前编码位',count(x.coded_errors),count(x.coded_count),share(x.coded_ber); ...
                '恢复的信息位',count(x.bit_errors),count(x.bit_count),share(x.ber); ...
                '含错信息块',count(x.block_errors),count(x.block_count),share(x.block_errors/x.block_count)};
            t_us = (0:numel(x.tx_preview_w)-1)/x.sample_rate_hz*1e6;
            stairs(tx,t_us,1e3*x.tx_preview_w,'Color',C.accent);
            plot(rx,t_us,1e6*x.rx_preview_a,'Color',C.series(3,:));
            title(tx,'发射光功率 · 首块样值'); ylabel(tx,'功率 (mW)'); grid(tx,'on');
            title(rx,'接收电流 · 同一时段'); ylabel(rx,'电流 (µA)'); xlabel(rx,'块内时间 (µs)'); grid(rx,'on');
            status.Value = {sprintf('%s · %s · 孔径半径 %.4g mm', ...
                x.modulation,fec.Items{strcmp(fec.ItemsData,fec.Value)},x.radius_m*1e3), ...
                sprintf('速率：净 %.4g Mb/s · 线路 %.4g Mb/s · 采样 %.4g MS/s', ...
                x.net_rate_bps/1e6,x.line_rate_bps/1e6,x.sample_rate_hz/1e6), ...
                sprintf('功率：发射均值 %.4g mW · 峰值 %.4g mW · 接收均值 %.4g µW', ...
                1e3*x.tx_mean_w,1e3*x.tx_peak_w,1e6*x.rx_mean_w)};
            status.Tooltip = sprintf('%s\n噪声带宽为案例的 %.4g 倍 · 种子 %u', ...
                char(x.scope),x.noise_bandwidth_ratio,x.seed);
            if strlength(x.baseband)>0
                status.Tooltip = sprintf('%s\n%s',status.Tooltip,x.baseband);
            end
        catch err
            status.Value = {err.message};
        end
    end

    function show_progress(fraction)
        status.Value = {sprintf('正在回放 %.0f%% …',100*fraction)};
        drawnow limitrate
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
