function ber = uwld_ook_midpoint_ber(receiver,power_on_w)
% 等概率 OOK，零电平光功率为零，已知两电平的中点阈值。
% P1 是已到达接收孔径的“1”电平功率，不再乘信道增益。
[on_a,sigma0,sigma1] = uwld_receiver_noise(receiver,power_on_w);
if strcmp(receiver.noise_model,'equivalent')
    ber = .5*erfc(on_a./(2*sqrt(2)*sigma0));
else
    % 使用同一个中点，对“0”和“1”各积分其实际噪声方差。
    half_current = on_a/(2*sqrt(2));
    ber = .25*(erfc(half_current./sigma0)+erfc(half_current./sigma1));
end
end
