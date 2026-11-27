function z = uwld_ook(rows,input_w,options)
% UWLd_OOK 慢衰落信道中理想 OOK 直接检测的条件误码概率。
% power_w 是 input_w 连续光发射时的孔径功率，h = power_w/input_w。
% 比特等概，发射“1”用 2*tx_avg_w，“0”用 0 W。
% 已知本帧 h 时，令 I1 = 响应度 * 耦合效率 * 2*tx_avg_w * h。
% 本模型在判决时刻加入相同方差的高斯电流噪声，阈值 I1/2。
% 各帧等时长、比特率恒定，每帧占相同比特权重。相机读出噪声只供定位。
if nargin < 3 || isempty(options)
    options = struct();
end
validateattributes(input_w,{'numeric'},{'real','finite','positive','scalar'},mfilename,'input_w');
assert(isstruct(options) && isscalar(options),'OOK 参数需为标量结构体。');
opts = struct('responsivity_a_w',0.3,'coupling',0.8,'sigma_a',2e-6,'tx_avg_w',input_w/2);
keys = fieldnames(options);
for i = 1:numel(keys)
    key = keys{i};
    assert(isfield(opts,key),'未知 OOK 参数 %s。',key);
    opts.(key) = options.(key);
end
validateattributes(opts.responsivity_a_w,{'numeric'},{'real','finite','positive','scalar'});
validateattributes(opts.coupling,{'numeric'},{'real','finite','>=',0,'<=',1,'scalar'});
validateattributes(opts.sigma_a,{'numeric'},{'real','finite','positive','scalar'});
validateattributes(opts.tx_avg_w,{'numeric'},{'real','finite','nonnegative','scalar'});

required = {'method','radius_m','power_w','seed','frame','time_s','included'};
assert(istable(rows) && all(ismember(required,rows.Properties.VariableNames)), ...
    '缺少跟踪功率表的 method、radius_m、power_w、seed、frame、time_s 或 included 列。');
assert(islogical(rows.included) && iscolumn(rows.included),'included 应为逻辑列向量。');
validateattributes(rows.power_w,{'numeric'},{'real','column'});
assert(all(isfinite(rows.power_w(rows.included)) & rows.power_w(rows.included)>=0), ...
    '纳入比较的孔径功率必须为有限非负数（W）。');
assert(all(isfinite(rows.radius_m) & rows.radius_m>0),'孔径半径须为正（m）。');

on_tx_w = 2*opts.tx_avg_w;
on_a_per_gain = opts.responsivity_a_w*opts.coupling*on_tx_w;
rows.channel_gain = rows.power_w/input_w;
rows.on_current_a = rows.channel_gain*on_a_per_gain;
rows.threshold_a = rows.on_current_a/2;
rows.conditional_ber = nan(height(rows),1);
scored = rows.included;
rows.conditional_ber(scored) = error_probability(rows.on_current_a(scored),opts.sigma_a);

group_keys = {'level','subharmonic_levels','dose','seed','method','radius_m'};
group_keys = group_keys(ismember(group_keys,rows.Properties.VariableNames));
[group_id,summary] = findgroups(rows(:,group_keys));
assert(all(isfinite(group_id)),'实验分组标识缺失。');
n = height(summary);
summary.frames_used = zeros(n,1);
summary.mean_gain = nan(n,1);
summary.mean_ber = nan(n,1);
summary.no_fade_ber = nan(n,1);
for k = 1:n
    select = scored & group_id==k;
    summary.frames_used(k) = nnz(select);
    if any(select)
        summary.mean_gain(k) = mean(rows.channel_gain(select));
        summary.mean_ber(k) = mean(rows.conditional_ber(select));
        % 与同一平均孔径功率下恒定信道比较，以观察时间起伏的影响。
        summary.no_fade_ber(k) = error_probability(on_a_per_gain*summary.mean_gain(k),opts.sigma_a);
    end
end

z = struct('rows',rows,'summary',summary,'options',opts,'input_reference_w',input_w, ...
    'tx_on_w',on_tx_w,'tx_off_w',0,'baseline',constant_gain_demo(on_a_per_gain,opts.sigma_a), ...
    'assumptions',struct( ...
    'detection','等概 OOK，已知每帧标量信道增益，零背景均值，逐帧中点阈值', ...
    'noise','0 和 1 均采用同一判决点等效高斯电流标准差（A）；示例接收参数待实测标定', ...
    'temporal','每帧内准静态、均匀时间采样和恒定比特率；符号间独立，无码间干扰', ...
    'averaging','对纳入比较的帧等权平均条件误码概率，时间相关性由独立种子分组处理'));
end

function pe = error_probability(on_a,sigma_a)
pe = 0.5*erfc(on_a/(2*sqrt(2)*sigma_a));
end

function base = constant_gain_demo(on_a_per_gain,sigma_a)
% 独立固定链路示例。标准化增益 h=0.02，采用和动态试验相同的收发参数。
h = 0.02;
n_bits = 200000;
seed = 647251;
stream = RandStream('mt19937ar','Seed',seed);
bits = rand(stream,n_bits,1) < .5;
on_a = h*on_a_per_gain;
sample_a = double(bits)*on_a + sigma_a*randn(stream,n_bits,1);
detected = sample_a >= on_a/2;
n_errors = nnz(bits~=detected);
observed = n_errors/n_bits;
% 对这次独立比特实验给出 Wilson 双侧 95% 区间，仅用于无衰落比特计数。
c = 1.959963984540054;
center = (observed+c^2/(2*n_bits))/(1+c^2/n_bits);
halfwidth = c/(1+c^2/n_bits)*sqrt(observed*(1-observed)/n_bits+c^2/(4*n_bits^2));
base = struct('channel_gain',h,'on_current_a',on_a,'threshold_a',on_a/2, ...
    'analytic_ber',error_probability(on_a,sigma_a),'mc_ber',observed,'rng_seed',seed, ...
    'bit_count',n_bits,'error_count',n_errors,'mc_wilson95',[max(0,center-halfwidth) min(1,center+halfwidth)]);
end
