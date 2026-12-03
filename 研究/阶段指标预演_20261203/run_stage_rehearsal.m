function run_stage_rehearsal(root,output,kind)
% 阶段指标假设工况，光学与通信各自保留原始统计。
arguments
    root (1,:) char
    output (1,:) char
    kind (1,1) string {mustBeMember(kind,["static","dynamic"])}
end
addpath(root,'-begin');
if ~isfolder(output), mkdir(output); end
modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM", ...
    "DCO-OFDM","DCO-OFDM-16QAM"];
fecs = ["None","RS","Turbo","LDPC"];
target = 3e-3;
radio_seed = 674203;
for distance = [100,101]
    p = uwld_defaults();
    p.distance_m = distance;
    p.bit_rate = distance*1e6;
    p.wavelength_m = 450e-9;
    p.input_w = 100;
    p.waist_m = 0.05;
    p.window_m = 0.20;
    p.grid = 288;
    p.layers = 160;
    p.absorption = 0.04;
    p.scattering = 0.01;
    p.main_radius_m = 0.05;
    p.dual = false;
    p.fov_deg = 10;
    p.chi_t = 1e-7;
    p.subharmonic_levels = 6;
    p.mc_seed = 731101;
    p.wave_seed = 731201;
    p.mc_count = 5;
    p.packets = 256000;
    p.nee = false; % 独立圆孔功率和时延都取普通 MC。
    p.noise_model = 'physical';
    p.noise_bandwidth_hz = p.bit_rate/2;
    p.decision_noise_rms_a = 2e-6*sqrt(p.bit_rate/1e6);
    p.turbulence = kind=="dynamic";
    p.frames = 1 + 49*p.turbulence;
    stem = fullfile(output,sprintf('%dm_%s',distance,kind));
    config = jsonencode(p,'PrettyPrint',true);
    writelines(config,stem+"_config.json",'Encoding','UTF-8');
    fprintf('%d m %s START\n',distance,kind);
    r = uwld_run(p,[],p.subharmonic_levels,false);
    aperture_power = r.waves{1}.metrics;
    arrivals = vertcat(r.scattering.arrivals{:,1});
    scatter_power = vertcat(arrivals.power_w);
    delay_s = [0;vertcat(arrivals.excess_delay_s)];
    gain_power = [r.analytic_ballistic_w(1);scatter_power/numel(arrivals)];
    assert(abs(sum(gain_power(2:end))-r.scattering.aperture_w(1))<1e-10*sum(gain_power));
    pd = sum(delay_s.*gain_power)/sum(gain_power);
    rse = std(r.scattering.aperture_by_seed_w(:,1))/sqrt(p.mc_count)/sum(gain_power(2:end));
    summary = table(distance,r.gaussian_radius_m,sum(gain_power),r.analytic_ballistic_w(1), ...
        sum(gain_power(2:end)),rse,numel(scatter_power), ...
        sqrt(sum(gain_power.*(delay_s-pd).^2)/sum(gain_power)),r.execution.elapsed_s, ...
        'VariableNames',{'distance_m','gaussian_radius_m','stationary_aperture_on_w', ...
        'analytic_ballistic_on_w','scatter_on_w','scatter_rse','mc_arrivals','rms_delay_s','optical_time_s'});
    writetable(summary,stem+"_optics.csv");
    writetable(aperture_power,stem+"_frames.csv");
    fprintf('%d m %s: optical %.3f s, hits=%d, scatter RSE %.3g\n', ...
        distance,kind,r.execution.elapsed_s,numel(scatter_power),rse);
    if kind=="static"
        [scores,margins] = static_compare(r,modes,fecs,radio_seed,target,sum(gain_power));
        writetable(margins,stem+"_ook_margin.csv");
        replay = [];
    else
        [scores,replay] = dynamic_compare(r,modes,fecs,radio_seed,target);
        writetable(replay.tracking,stem+"_tracking.csv");
        writetable(replay.stats,stem+"_tracking_summary.csv");
    end
    writetable(scores,stem+"_ber.csv");
    save(stem+"_raw.mat",'r','scores','replay','-v7.3');
    fprintf('%d m %s DONE rows=%d\n',distance,kind,height(scores));
end
end

function [scores,margins] = static_compare(r,modes,fecs,seed,target,total)
rows = {};
margin_rows = {};
for noise = ["physical","equivalent"]
    rr = r;
    rr.parameters.noise_model = char(noise);
    c = uwld_receiver_settings(rr.parameters);
    threshold = fzero(@(power) midpoint_ber(c,power)-target,[0 total*max(2,1/total)]);
    margin_rows(end+1,:) = {noise,total,threshold,10*log10(total/threshold),midpoint_ber(c,total)}; %#ok<AGROW>
    for mode = modes
        f = uwld_modem_format(mode);
        factors = 1;
        if f.peak_relative>2, factors = [1 2/f.peak_relative]; end
        for factor = factors
            scaled = rr;
            scaled.parameters.input_w = rr.parameters.input_w*factor;
            scaled.analytic_ballistic_w = rr.analytic_ballistic_w*factor;
            scaled.scattering.arrivals = cellfun(@(a) scale_arrival(a,factor), ...
                rr.scattering.arrivals,'UniformOutput',false);
            for fec = fecs
                codec = uwld_modem_codec(fec);
                blocks = max(4,ceil(100000/codec.k));
                x = uwld_modem_replay(scaled,1,mode,fec,r.parameters.bit_rate,blocks,seed);
                rows(end+1,:) = score_row(x,1,"fixed",noise,factor,target,x.rx_mean_w); %#ok<AGROW>
            end
        end
    end
    fprintf('static %s: %d BER rows\n',noise,size(rows,1));
end
scores = score_table(rows);
margins = cell2table(margin_rows,'VariableNames',{'noise_model','rx_on_w', ...
    'required_on_w','ook_midpoint_power_margin_db','analytic_midpoint_ber'});
end

function b = midpoint_ber(c,power)
[current,s0,s1] = uwld_receiver_noise(c,power);
b = 0.25*(erfc(current/(2*sqrt(2)*s0))+erfc(current/(2*sqrt(2)*s1)));
end

function a = scale_arrival(a,factor)
a.power_w = a.power_w*factor;
end

function [scores,replay] = dynamic_compare(r,modes,fecs,seed,target)
s = uwld_current_replay_data(r,1,"medium",[],IncludeProtected=true);
ch = uwld_replay_channel(r,1,s);
common = s.included & s.protected.included;
assert(any(common),'四种对准方法无共同有效帧。');
ballistic = [ch.ballistic_w ch.protected_ballistic_w];
scattered = [ch.scatter_w ch.protected_scatter_w];
methods = ["fixed","previous","velocity","protected"];
commands = cat(3,s.command_xy_m,s.protected.command_xy_m);
tracking_rows = cell(numel(methods),1);
track_stats = cell(numel(methods),10);
aperture_power = ballistic+scattered;
camera_scale = abs(mean(diff(s.camera_axis_m)));
for j = 1:numel(methods)
    command = commands(:,:,j);
    error_px = vecnorm(command-s.truth_xy_m,2,2)/camera_scale;
    measured_error_px = vecnorm(s.measured_xy_m-s.truth_xy_m,2,2)/camera_scale;
    eligible = s.frame0>=2;
    if j==numel(methods)
        own = s.protected.included;
    else
        own = s.included_by_method(:,j);
    end
    w = aperture_power(common,j);
    tracking_rows{j} = table(repmat(methods(j),numel(common),1),s.frame0,s.time_s,eligible,own,common, ...
        s.truth_xy_m(:,1),s.truth_xy_m(:,2),s.measured_xy_m(:,1),s.measured_xy_m(:,2), ...
        command(:,1),command(:,2),error_px,measured_error_px,aperture_power(:,j), ...
        'VariableNames',{'method','frame','time_s','eligible','valid','common', ...
        'reference_x_m','reference_y_m','estimate_x_m','estimate_y_m','command_x_m','command_y_m', ...
        'command_error_px','localization_error_px','aperture_on_w'});
    track_stats(j,:) = {methods(j),nnz(eligible),nnz(eligible & own),nnz(common), ...
        nnz(eligible & own & error_px<=5),sqrt(mean(error_px(common).^2)), ...
        min(w),mean(w),var(w,1)/mean(w)^2,nnz(~all(isfinite(s.measured_xy_m(eligible,:)),2))};
end

rows = {};
details = cell(numel(modes),numel(fecs));
for m = 1:numel(modes)
    mode = modes(m);
    f = uwld_modem_format(mode);
    factor = min(1,2/f.peak_relative); % 每种方式限制到 100 W 峰值。
    for k = 1:numel(fecs)
        fec = fecs(k);
        x = uwld_replay_modem(factor*ballistic,factor*scattered,s.frame0,seed,common, ...
            s.fps,s.input_w*factor,r.parameters,mode,fec,r.parameters.bit_rate,1, ...
            ScatterDelay=ch.delay{1});
        details{m,k} = x;
        for j=1:numel(methods)
            rx_mean = mean(aperture_power(common,j))*x.tx_mean_w/r.parameters.input_w;
            rows(end+1,:) = score_row(x,j,methods(j),"physical",factor,target,rx_mean); %#ok<AGROW>
        end
    end
    fprintf('dynamic %s: %d BER rows\n',mode,size(rows,1));
end
scores = score_table(rows);
replay = struct('details',{details},'tracking',vertcat(tracking_rows{:}), ...
    'stats',cell2table(track_stats,'VariableNames',{'method','eligible','valid','common','within_5px', ...
      'command_rmse_px','min_on_w','mean_on_w','scintillation','camera_nondetections'}));
end

function row = score_row(x,j,method,noise,factor,target,rx_mean)
if isfield(x,'total_coded_errors')
    coded_errors = x.total_coded_errors(j);
    bit_errors = x.total_bit_errors(j);
    block_errors = x.total_block_errors(j);
    frames = nnz(x.included(:,j));
    frames_over_target = nnz(x.bit_errors(:,j)/(x.info_bits_per_block*x.blocks_per_frame)>target);
else
    coded_errors = x.coded_errors;
    bit_errors = x.bit_errors;
    block_errors = x.block_errors;
    frames = 0;
    frames_over_target = 0;
end
row = {x.mode,x.fec,method,noise,factor,x.net_rate_bps,x.line_rate_bps,x.sample_rate_hz, ...
    x.tx_mean_w,x.tx_peak_w,rx_mean,coded_errors,x.coded_count(j),x.coded_ber(j), ...
    bit_errors,x.bit_count(j),x.ber(j),block_errors,x.block_count(j), ...
    x.coded_ber(j)<=target,x.ber(j)<=target,x.clip_fraction,frames,frames_over_target};
end

function scores = score_table(rows)
scores = cell2table(rows,'VariableNames',{'modulation','fec','method','noise_model','power_scale', ...
    'net_bps','line_bps','sample_hz','tx_mean_w','tx_peak_w','rx_mean_w','coded_errors','coded_bits', ...
    'pre_ber','info_errors','info_bits','post_ber','error_blocks','blocks','pre_meets_reference', ...
    'post_meets_reference','clip_fraction','frames','frames_over_post_ber_reference'});
end
