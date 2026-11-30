function out = uwld_cir_replay(r,aperture,modulation,bit_rate,bit_count,seed)
% 居中固定孔径。普通 MC 到达时延用于散射，弹道光取解析高斯基线的零超时延。
arguments
    r (1,1) struct
    aperture (1,1) double {mustBePositive,mustBeInteger} = 1
    modulation (1,1) string {mustBeMember(modulation,["OOK","2-PPM"])} = "OOK"
    bit_rate (1,1) double {mustBePositive,mustBeFinite} = 1e6
    bit_count (1,1) double {mustBeInteger,mustBePositive,mustBeLessThanOrEqual(bit_count,1e7)} = 100000
    seed (1,1) double {mustBeNonnegative,mustBeInteger} = 671281
end
c = uwld_receiver_settings(r.parameters);
assert(aperture<=numel(r.aperture_radii_m),'无所选孔径。');
delay = 0;
power = r.analytic_ballistic_w(aperture);
s = r.scattering;
if r.parameters.mie && r.parameters.scattering>0 && ~strcmp(r.parameters.mode,'preview')
    assert(isfield(s,'arrivals'), 'UWLD:CIRUnavailable','这个归档没有光子到达光程，请重新运行散射分支。');
    scattered = vertcat(s.arrivals{:,aperture});
    delay = [delay;vertcat(scattered.excess_delay_s)];
    power = [power;vertcat(scattered.power_w)/numel(scattered)];
end
assert(sum(power)>0,'所选居中孔径的光功率为零。');
power = power(:);
slots_per_bit = 1+double(modulation=="2-PPM");
slot_period = 1/(bit_rate*slots_per_bit);
d = delay/slot_period;
k = floor(d);
assert(all(k<=20000),'此符号率下信道尾迹超过 20000 个时隙。');
f = d-k;
taps = accumarray([k+1;k+2],[power.*(1-f);power.*f]);
assert(abs(sum(taps)-sum(power))<1e-12*sum(power),'时隙重分箱功率账本不闭合。');
assert(bit_count*slots_per_bit*numel(taps)<=5e8,'该符号率和比特数的卷积预算过大。');
warmup = ceil(numel(taps)/slots_per_bit);
stream = RandStream('mt19937ar','Seed',seed);
bits = rand(stream,warmup+bit_count,1)<.5;
if modulation=="2-PPM"
    symbols = reshape([~bits,bits].',[],1);
else
    symbols = bits;
end
signal = max(filter(taps,1,double(symbols)),0);
[on,~,sigma] = uwld_receiver_noise(c,signal);
measured = on+sigma.*randn(stream,size(on));
if modulation=="2-PPM"
    decisions = measured(2:2:end)>measured(1:2:end);
else
    full_on = uwld_receiver_noise(c,sum(power));
    decisions = measured>=full_on/2;
end
errors = nnz(decisions(warmup+1:end)~=bits(warmup+1:end));
mean_delay = sum(delay.*power)/sum(power);
out = struct('modulation',modulation,'bit_rate_bps',bit_rate,'seed',seed, ...
    'bit_count',bit_count,'bit_errors',errors,'ber',errors/bit_count, ...
    'radius_m',r.aperture_radii_m(aperture),'slot_period_s',slot_period, ...
    'mean_delay_s',mean_delay,'rms_delay_s',sqrt(sum(power.*(delay-mean_delay).^2)/sum(power)), ...
    'ballistic_w',power(1),'scattered_w',sum(power(2:end)),'tap_power_w',taps, ...
    'scatter_arrivals',numel(power)-1,'receiver',c, ...
    'scope','静态居中孔径与模拟接收机，零超时延弹道光与普通 MC 散射');
end
