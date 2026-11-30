function rnv_smoke_v1()
% 小测试：验证目录、缓存会话、接收机参数传递、单位与输出列；并对齐原扫描 CSV 两行。
root = pwd;
load(fullfile(root,'work','session_10m.mat'),'sc');
fprintf('cached_session: seed=%d F=%d included=%d radii=%s methods=%s\n', sc.seed, numel(sc.frame0), nnz(sc.included), mat2str(sc.radii_m(:).'), strjoin(cellstr(sc.methods(:).'),','));
mkcal = @(sig) struct('responsivity_a_w',0.30,'coupling',0.80,'decision_noise_rms_a',sig,'source','smoke: R=0.30 eta=0.80');
base = struct('protocol_id','rnv-20261127-150521','case_id','smoke','light_field','10m_archive_UWLD_20261125_195750','distance_m',10,'notes','smoke');
mA = base; mA.case_id='smoke_A_ref_seed638000'; mA.notes='对齐 10m接收噪声扫描.csv 0.10 uA 行';
rA = rnv_measure_methods(sc,"previous",3e-3,0.10e-6,double(sc.seed),mkcal(0.10e-6),mA);
fprintf('A: hard_err=%d ber=%.15g (ref_ber=1.83092697216991e-06) ldpc_err=%d cw=%d/%d coded_bits=%d info_bits=%d power=%.6f/%.6f/%.6f uW\n', ...
    rA.hard_errors_uncoded, rA.ber_hard_uncoded, rA.ldpc_errors, rA.failed_codewords, rA.codewords, rA.coded_bits, rA.info_bits, rA.power_min_uW, rA.power_mean_uW, rA.power_max_uW);
assert(rA.coded_bits==3823200 && rA.info_bits==1911600 && rA.codewords==59, '分母不符');
assert(rA.hard_errors_uncoded==7 && abs(rA.ber_hard_uncoded-1.83092697216991e-06)<1e-18, 'smoke A 未复现参考 BER');
assert(rA.ldpc_errors==0 && rA.failed_codewords==0, 'smoke A LDPC 不符');
mB = base; mB.case_id='smoke_B_seed638001'; mB.notes='主工况接收种子 638001';
rB = rnv_measure_methods(sc,"previous",3e-3,0.10e-6,638001,mkcal(0.10e-6),mB);
mC = base; mC.case_id='smoke_C_ref_seed638000'; mC.notes='对齐 CSV 2.00 uA 行';
rC = rnv_measure_methods(sc,"previous",3e-3,2.00e-6,double(sc.seed),mkcal(2.00e-6),mC);
fprintf('C: hard_err=%d ber=%.15g (ref=0.406230644486294) ldpc_err=%d (ref=777139) cw=%d/%d\n', ...
    rC.hard_errors_uncoded, rC.ber_hard_uncoded, rC.ldpc_errors, rC.failed_codewords, rC.codewords);
assert(abs(rC.ber_hard_uncoded-0.406230644486294)<1e-12 && rC.ldpc_errors==777139, 'smoke C 未复现参考值');
T = struct2table([rA; rB; rC]);
writetable(T,fullfile(root,'结果','冒烟测试.csv'),'Encoding','UTF-8');
disp(T(:,{'case_id','noise_rms_uA','frames_included','hard_errors_uncoded','ber_hard_uncoded','ldpc_errors','failed_codewords','codewords','info_bits','coded_bits','power_mean_uW','ideal_ber_weighted'}));
fprintf('SMOKE_OK\n');
end
