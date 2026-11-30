
# -*- coding: utf-8 -*-
import csv
OUT = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五'
H=['item_id','模块','指标/声明','报告值','复算值','方法（读取的文件+计算式）','容差','等级','说明/证据']
rows=[]
def add(i,mod,item,rep,mine,method,tol,grade,note):
    rows.append([i,mod,item,rep,mine,method,tol,grade,note])

add('S01','SHA','SHA256_交付表行数与文件覆盖','38 行；覆盖本阶段交付物','38 行；磁盘 39 个文件，未列者仅 SHA256.csv 自身 → 覆盖 38/38','os.walk 全目录 39 文件 与 SHA256.csv 的 file 列做集合差','集合完全相等','A','listed-missing=∅；unlisted=[SHA256.csv]（自指不列属常规）')
add('S02','SHA','SHA256.csv 逐行 sha256 与 bytes','38 个哈希+字节数','38/38 全匹配，差异 0','hashlib.sha256 分块读取每个 file，与表内 sha256、os.path.getsize 与 bytes 比较','逐字节相等','A','mismatch=0')
add('S03','SHA','输入SHA256_复核.csv 的 match 逻辑','21 行 match=True','21/21：sha256_before==sha256_after==实测哈希 且 match=True','对 21 个绝对路径重算 sha256，比较 before/after 与 match 三列一致性','逐字节相等','A','不一致=0；缺失文件=0')
add('S04','SHA','21 个输入文件当前存在且未被改动','复核表未显式声明','21/21 存在，哈希与 after 一致','os.path.exists + 重算 sha256','逐字节相等','A','本阶段只读，未触发改动')

add('P01','参数表','行数/列结构','29 项参数记录','29 行 × 9 列，列名齐全','csv.DictReader(物理与设备参数来源表.csv)，统计行数与键集','行数=29','A','subsystem 分布：发射端3/水体6/颗粒3/湍流7/接收光学1/接收机3/相机6=29')
add('P02','参数表','provenance 分类与“实测”条目数','29 项均为历史仿真/文献/待测，实测 0','历史仿真设定21、文献参考3、模型方法1、设定值推导1、待测2、历史对照设定1；provenance=“实测”共 0 条','对 provenance 列做 Counter；检索字符串“实测”','计数=0','A','与报告“接收机及相机参数尚待实际设备标定”一致；无任何实测溯源')
add('P03','参数表','measurement_needed 完备性','逐项给出待测项','29/29 非空；value 空仅 2 行（活跃Nikishov外尺度、PSF与MTF，均 provenance=待测）','逐列检查空串','非空率 100%','A','两处空 value 属“待测”占位，语义自洽')
add('P04','参数表','5 m 基线光学/水体量与协议和代码一致','532 nm、5 m、1 mW、0.8 mm、a=0.05、b=0.5、n=1.333','wavelength_m=5.32e-7、distance_m=5、input_w=1e-3、waist_m=8e-4、absorption=0.05、scattering=0.5、water_index=1.333 全等','scipy.io.loadmat(原始/5m通信与物理验证.mat) 的 p 结构逐字段与参数表数值比较；冻结协议.json 交叉核对','相对差 0','A','另冻结协议 aperture_m=[0.003,0.00055]、grid=288、window_m=0.024 亦与 p 一致')
add('P05','参数表','湍流参数 chi_T/ε/ν/ω','4e-6 K²/s；1e-6/1e-6；-3','p.chi_t=4e-6、epsilon=1e-6、nu=1e-6、omega=-3，全等','同上，从 MAT p 结构读取','相对差 0','A','spectrum=nikishov 亦与参数表“Nikishov 型”一致')
add('P06','参数表','接收机 0.30 A/W、0.80、2 µA、500 kHz、1 Mb/s','0.30/0.80；2；500000；1e6','responsivity=0.3、coupling=0.8、decision_noise_rms=2e-6、noise_bandwidth=500000、bit_rate=1e6 全等','MAT receiver 结构与参数表/冻结协议 link 段比较','相对差 0','A','noise_model=equivalent，与“等效高斯”口径一致')
add('P07','参数表','相机 5 µm、倍率 0.06/0.03、曝光 0.5/4/20 ms、12 bit、QE 0.65、满阱 12000、暗 0.5、读 2、背景 500/40000/500000、分光 2e-8','同左','相机协议.json 全部字段逐一相等；本阶段逐帧 CSV 的三档曝光 0.0005/0.004/0.02 s 与三档 bg 1/2/3 与之对应','json.load(阶段四/相机协议.json) 与参数表 value/unit 单元逐一对照；逐帧 CSV distinct 值交叉核对','逐字段相等','A','参数表“折算至 532 nm”与协议 photon_wavelength_m=5.32e-7 一致')
add('P08','参数表','η=(ν³/ε)^(1/4) 设定值推导','1 mm','(1e-18/1e-6)^0.25 = 1.000000e-3 m','(nu**3/epsilon)**0.25，nu=epsilon=1e-6','相对差 1e-15','A','与 δν 定义式一致')
add('P09','参数表','Nikishov 窗口最低非零横向角频率','约 261.8 rad/m','2π/0.024 = 261.7994 rad/m','2*pi/p.window_m，window_m=0.024','相对差 1e-4','A','261.7994 与 261.8 一致')
add('P10','参数表','纯水 532 nm 吸收文献插值 a=0.04444 m⁻¹','0.04444 m⁻¹（Pope & Fry 1997，530.0/532.5 线性插值）','未独立复算','需 Pope&Fry 1997 原始表值（AO 36:8710）','—','B','工作区内无该文献表；数值量级与公开值 0.0443–0.0445 m⁻¹ 相符，但插值过程无法逐位复核')
add('P11','参数表','Petzold 两站 c=a+b 内部自洽','清澈 0.114/0.037/0.151；浑浊 0.366/1.824/2.190 m⁻¹','0.114+0.037=0.151；0.366+1.824=2.190，均精确','对两行 (a,b,c) 做加法校核','绝对差 0','A','站号/日期 530 nm 描述自洽（AUTEC 8 1971-07-13；NUC 2040 1971-10-05）')
add('P12','参数表','Petzold 站点数值本身','同上','未独立复算','需 Petzold 1972 报告原表（escholarship uc/item/73p3r43q）','—','B','文献原始表不在工作区；报告已声明“图例与迭代表有差异，沿用一套表值并注明”，属已披露风险')
add('P13','参数表','对照 von Kármán 内/外尺度 0.001/0.1 m','0.001/0.1 m','未独立复算（MAT p 只保留 turbulence_spectrum=nikishov，未携带该两值）','需逐行核对 uwld_wave.m 的 von Kármán 分支常量','—','B','该行标注“历史对照设定，与 5 m 活跃谱区分”，非本轮计算输入，不影响 5 m 结果')
add('P14','参数表','“实测”条目数 应为 0','0','0','Counter(provenance) 中无“实测”','=0','A','与报告 5A 结论“各项测量全部列为待测”一致')

add('C01','相机','逐帧记录总数 = 8208×4×3','98,496','98,496；且 unique(grid,camera_id,wave_seed,frame)=8208，unique(camera_id,correction,method)=98,496','csv 读取 结果/相机定位逐帧.csv，做唯一键计数','=98,496','A','8208 = 2 grid × 3 seed × 1368；每个图像键恰好 12 条（4 方法×3 扣除）')
add('C02','相机','分组统计组数','2,160','2,160（开发 864 = 432×2；评价 1,296 = 432×3），CSV 无重复键','按 (split,seed,grid,power,exposure,bg,method,correction) 重建分组并做键集合比对','键集合完全相等','A','432 = 2grid×2power×3exp×3bg×4method×3corr')
add('C03','相机','2160 组 rmse/q95/one_pixel/out_of_roi/saturation 复算','见 结果/相机定位分组统计.csv','全部字段最大差异 0（samples/finite 整数相等；5 个浮点列相对差 0）','numpy: rmse=sqrt(mean(e²))、q95=np.quantile(e,.95)、one_pixel=100*mean(flag)、out_of_roi=100*Σ(in_roi=0&finite=1)/n、sat=100*mean(sat_frac)，e 仅取有限值','相对差 ≤1e-12','A','与作者 p5_analysis 口径独立实现，结果逐位一致')
add('C04','相机','报告表 1 mW 弱背景：边缘中位数/稳健平面 RMSE、单像元成功率','82.0 / 127.9 µm；54.6% → 19.7%','82.01 / 127.89 µm；54.61% → 19.74%（n=76）','逐帧 CSV 过滤 split=评价,seed=合计,grid=1,power=1,exposure=0.004,bg=1,method=灰度加权,corr=1/2 后重算','RMSE ≤0.05 µm；成功率 ≤0.1 pp','A','报告取整正确；q95 分别为 115.19/183.35 µm')
add('C05','相机','报告表 1 mW 中背景','1,506.4 / 703.4 µm；0% → 0%','1,506.39 / 703.36 µm；0.00%→0.00%（n=76）','同上，bg=2','≤0.05 µm','A','q95 1725.05/882.85 µm；中背景 1 像元内成功率确为 0')
add('C06','相机','报告表 5 mW 弱背景','17.6 / 31.4 µm；100% → 100%','17.64 / 31.37 µm；100.00%→100.00%（n=76）','同上，power=5,bg=1','≤0.05 µm','A','q95 25.04/43.57 µm')
add('C07','相机','报告表 5 mW 中背景','1,179.1 / 440.7 µm；0% → 0%','1,179.06 / 440.67 µm；0.00%→0.00%（n=76）','同上，power=5,bg=2','≤0.05 µm','A','q95 1349.36/560.34 µm')
add('C08','相机','灰度质心逐种子配对比较 216 行','见 结果/灰度质心逐种子配对比较.csv','216/216 行 mse_ratio/one_pixel_delta_pp/baseline_rmse/test_rmse 相对差 0；n/结构标记不一致 0','按 (corr,camera_id) 重配 baseline vs test，np.mean(b²)/np.mean(a²)、100*mean(onepix_test-onepix_base)','相对差 ≤1e-12','A','weak_guard/mid_guard 布尔复算 216/216 一致')
add('C09','相机','评价工况守门计数','中背景 24 组全降误差、6 组同时提高；弱背景 22/24；加开运算 7/24 与 21/24','稳健平面：mid mse<1 = 24/24，mid_guard = 6/24；weak_guard = 22/24。加开运算：mid mse<1 = 24/24，mid_guard = 7/24；weak_guard = 21/24','从配对比较 CSV 与逐帧 CSV 双路径统计（评价侧 2 seed × 2 grid × 2 power × 3 exp = 24 组/指标）','计数完全相等','A','与报告“两个方案均未满足全部组的替换要求”结论方向一致')
add('C10','相机','评价种子划分 638000 开发、638001/638002 评价，无泄漏','dev=[638000]，evaluation=[638001,638002]','逐帧 CSV 中 is_evaluation 与 wave_seed 严格一一对应（638000→0，其余→1）；每个图像键只属一个 seed；冻结协议 camera 段一致','从逐帧 CSV 建 seed→is_evaluation 映射并与冻结协议比较','映射完全相等','A','曝光/功率/repeat 三向随机化在两侧均完整出现，无跨侧共用图像')
add('C11','相机','历史逐帧误差最大差','4.08×10⁻¹⁰ µm','MAT referenceError = 4.0745362639×10⁻¹⁰ µm；我用逐帧 CSV vs 阶段四逐项 CSV 直接比较得 max|Δ|=0','scipy.io.loadmat(原始/相机配对评分.mat) 的 referenceError 字段；另将 逐帧(correction=1) 与 阶段四/结果/相机定位逐项.csv 按 (camera_id,method) 配对做 32,832 条 |误差差|','≤0.001 µm（冻结协议 baseline_tol_um）','A','量级与“≤1e-10 µm”一致；报告写成 4.08e-10 而存储值按 3 位有效取整应为 4.07e-10，属取整偏差 5.5×10⁻¹³ µm')
add('C12','相机','“0.06 倍”口径可追溯性','报告表头为“0.06 倍，4 ms”','逐帧 CSV 无 magnification 列；经阶段四 hash 锁定表确认 grid=1↔0.06×（16,416 行）、grid=2↔0.03×（16,416 行），报告表数值恰等于 grid=1 子集','Counter((grid,magnification)) on 阶段四/结果/相机定位逐项.csv；对照 grid=1 复算表','—','A','数值可追溯但证据链跨阶段；阶段五逐帧表宜补 magnification 字段（已由输入SHA256锁定，不影响数值）')
add('C13','相机','one_pixel 与阶段四 success_one_camera_pixel 一致','—','32,832/32,832 一致，NaN 位置也一致（NaN 不一致 0）','逐条比较 one_pixel 与 success_one_camera_pixel 逻辑值','不一致数=0','A','说明 dist≤一个物方像元 的判据在两次运行间保持')
add('C14','相机','从原始 ADC 图独立重算 4 种定位算法','已复算（作者实现）','未重算','需自行实现边缘鲁棒平面(bisquare 迭代)、movmin/movmax 开运算、阈值质心与椭圆高斯，并读取阶段四 原始/camera_grid1,2.mat','—','D','时间盒内未执行；本轮改由两条独立聚合路径（逐帧 CSV→组统计；逐帧 correction=1→阶段四逐项 CSV）验证内部一致性，算法本身的数值正确性仍依赖作者实现')

add('L01','BER','静态误码计数与 BER','18/500,000=3.60×10⁻⁵；36,227/500,000=7.2454%','k/n 精确等于 3.6e-05 与 0.072454，差异 0','float(errors)/bits，并核对 CSV ber 列与 MAT cir.bit_errors/bit_count','绝对差 0','A','MAT cir 两个单元的 bit_errors=18/36227、bit_count=500000 与 CSV 一致')
add('L02','BER','Clopper–Pearson 95% 区间','[2.1336×10⁻⁵, 5.6895×10⁻⁵]；[7.17369%, 7.31760%]','[2.133601666e-05, 5.689492610e-05]；[0.07173692038, 0.07317603853]','scipy.stats.beta.ppf：lo=B(0.025;k,n-k+1)，hi=B(0.975;k+1,n-k)','相对差 ≤1e-14','A','与 CSV 列差 ≤3.3e-15')
add('L03','BER','判决裕量 [I1/(2σ)]²','11.7630 / 3.2688 dB','11.7630434923 / 3.2687549048 dB（I1=P·0.30·0.80，σ=2 µA）','I1=total_on_w*0.3*0.8；10*log10((I1/(2*2e-6))**2)','绝对差 ≤1e-12 dB','A','P 取 CSV total_on_w，与 MAT taps.sum()*rc 相对差 ≤2.7e-15')
add('L04','BER','平坦等效高斯解析 BER','5.35463×10⁻⁵ / 0.0725683','5.354629741e-05 / 0.0725682876','0.5*erfc(I1/(2*sqrt(2)*sigma))','相对差 ≤1e-13','A','与 CSV flat_analytic_ber 列一致（决定论公式，无 RNG）')
add('L05','BER','零误码 95% 单边上界公式','报告未对两行给出（两行 errors>0）','1-0.05^(1/500000)=5.991447×10⁻⁶；两行 one_sided_upper 列存 0（=逻辑假占位）','1-0.05**(1/n)；并检查 p5_link 的 -expm1(log(.05)/n) 等价','解析恒等','A','无零误码工况，该列在本批为占位值，未用于任何结论；若 k=0 时公式正确')
add('L06','BER','CIR 抽头账本闭合与第二抽头比例','第二抽头比例约 9.47×10⁻⁹ 与 5.31×10⁻¹⁰','taps.sum()=ballistic+scattered（相对差 ≤2.7×10⁻¹⁵）；tap2/tap1=9.4701×10⁻⁹ 与 5.3119×10⁻¹⁰','MAT cir{k}.tap_power_w 与 ballistic_w/scattered_w 比较；np.sort 取前两大之比','相对差 ≤1e-12','A','taps 长度 2，与“重分箱后第二抽头”描述一致；第二抽头功率 6.11×10⁻¹³ / 1.29×10⁻¹⁴ W')
add('L07','BER','独立 OOK 蒙特卡洛（自写 RNG）复现误码量级','18 / 36,227 于 500,000 比特','自写 numpy OOK（中点阈值、σ=2 µA、taps 卷积、default_rng(20261130+i)）：23 / 36,025 误码；相对 CSV 的二项检验 p=0.145 / 0.136','rx=conv(tx,taps/taps.sum())[:n]+N(0,σ)；判决 rx>=thr；np.count_nonzero','p>0.05（同分布）','A','统计一致；作者计数由 MATLAB RandStream 锁定，无法逐比特复现同一实现，故只能做分布一致性检验')
add('L08','BER','静态重放所用比特种子与冻结协议一致','冻结协议 link.ber_seed=680331','MAT cir{1,2}.seed 均为 680332（=ber_seed+1），680331 仅用于先行合成 AWGN 对照','读取 冻结协议.json 与 MAT cir.seed','应记录一致','C','差异量级：种子偏 1。不影响任何数值，但“开跑前锁定”的协议未记录实际重放种子，属统计可复现性记录缺项')
add('L09','BER','三种子能量账本最大相对残差','4.44×10⁻¹⁶','[0, 0, 4.4408920985×10⁻¹⁶]，max=4.44×10⁻¹⁶','读取 结果/5m静态MC功率账本.csv 的 relative_closure_error 列取 max','max ≤1e-12','A','与冻结协议 energy_relative_error=1e-12 判据一致（实测远优）')
add('L10','BER','Mie 角分布归一化诊断值','约 1.00000070','s.sphere.phase_integral=1.0000007003847','读取 MAT s.sphere.phase_integral','相对 1 偏差 ≤1e-6','A','另 q_abs=0、c_abs=0 与“1.4+0i”无吸收颗粒设定一致')
add('L11','BER','散射到达样本数','644 / 62','644 / 62；且 MAT s.arrivals 三组计数 (223,20)+(193,19)+(228,23) 分别求和得 644 与 62','从 结果/5m散射到达光程权重.csv 按 radius 计数；与 MAT s.arrivals 与 ledger 的 circle_scattered_hits 交叉核对','计数完全相等','A','ledger 列 circle_scattered_hits_1/2 亦为 223/193/228 与 20/19/23')
add('L12','BER','散射功率 99% 累积超时延','3.88 ps / 0.865 ps','3.876929×10⁻¹² s / 8.653032×10⁻¹³ s','对 到达权重 CSV 按 excess_delay 升序、权重归一化后累积，取 searchsorted(0.99)','相对差 ≤1e-12','A','与 CSV 列 scattered_power_p99_delay_s 逐位一致')
add('L13','BER','三组散射功率 RSE','5.09% / 5.82%','5.09140996% / 5.81538792%','RSE=100*(std(aperture_by_seed_w,ddof=1)/sqrt(3))/mean','相对差 ≤1e-9','A','ddof=0 会给出 4.157%/4.748%，可确认作者用样本标准差(n-1)，属常规选择')
add('L14','BER','平均/均方根时延列','mean 9.4701×10⁻¹⁵ s；rms 6.5433×10⁻¹³ s（半径 3 mm）','mean=9.4701142772×10⁻¹⁵（相对差 1.8×10⁻¹⁵）；rms=6.54260×10⁻¹³（相对差 1.0×10⁻⁴）；0.55 mm 行 rms 相对差 6.5×10⁻⁴','mean=Σt·w/(ballistic+scattered)；rms=sqrt(Σw(t-mean)²/(ballistic+scattered))，w 取到达 CSV 的 power_w','mean 1e-12；rms 1e-3（相对）','A','分母须为总接收功率而非散射功率（散射仅占 0.99%/0.25%）；rms 的 1e-4 级差来自功率列按 mc_count 归一后的末位，量级 6.5e-4 仍远小于 1e-3')

add('O01','光学','z_R 与 w(L)','1.127125 mm','z_R=5.0378863245 m；w(L)=1.127124764323 mm（两轴二阶矩亦为 1.127124764324 mm）','z_R=π n w0²/λ0（n=1.333,w0=0.8 mm,λ0=532 nm）；w(L)=w0*sqrt(1+(L/z_R)²)；与 CSV analytic_width/wave_x_width/wave_y_width 比较','相对差 ≤1e-12','A','288×288 波动网格的两轴宽度与解析值逐位相同（相对差 0）')
add('O02','光学','两孔径解析功率','R3=1.0000（0.99999930）；R055=0.37887574','F(3 mm)=0.9999992975219；F(0.55 mm)=0.3788757417304；CSV R3/R055_analytic_w 相对差 ≤5.6×10⁻¹⁶','F(R)=1-exp(-2R²/w(L)²)，乘窗口功率 1 mW','相对差 ≤1e-12','A','无吸收/仅吸收/弹道消光三工况的解析列均由此式复现')
add('O03','光学','孔径显式圆孔积分相对解析误差最大值','0.0934%','独立精确圆-矩形交面积积分（scipy.integrate.quad）得 R3 权重和=0.999999278340、R055=0.378521945422，相对解析 -1.918×10⁻⁸ 与 -9.338057×10⁻⁴ → max=0.0934%','Σ_pixel W_ij·Area(disk∩pixel)/dx² / ΣW，W=exp(-2r²/w(L)²)，N=288/dx=24mm/N；与 结果/高斯传播与孔径核验.csv 的 R3/R055_wave_w、rel_error 列比较','相对差 ≤1e-9','A','wave_w 两值逐位复现（0.999999278340/0.378521945422），rel_error 列亦复现；另一孔径误差 -1.9×10⁻⁸ 与冻结协议 0.5% 容差一致')
add('O04','光学','均匀吸收比例','0.7788007831','e^{-0.25}=0.7788007830714049（10 位 0.7788007831）；正式入口 CSV 三行 ratio=0.778800783071406/…405/…405','math.exp(-0.05*5)；逐行比较 结果/正式入口均匀吸收回归.csv 的 ratio 与 expected','相对差 ≤1e-15','A','window/R3/R055 三行比值相同，说明吸收与孔径积分可分离；与冻结协议 1e-12 能量判据一致')

add('F01','慢衰落','慢衰落样本数','3 种子 × 2 孔径 × 100 帧 = 600','600 行，每个 (seed,radius) 组恰 100 帧，frames_used=100','读取 结果/5m慢衰落OOK逐帧.csv 与 汇总.csv 计数比对','=600','A','逐帧表方法列全为 dynamic_joint_centered')
add('F02','慢衰落','三种子平均增益','64.480 / 64.458 / 64.452 µW（3 mm）；22.250 / 16.885 / 16.402 µW（0.55 mm）','64.480172/64.457948/64.452414 µW；22.249952/16.885424/16.402388 µW（相对差 ≤1.4×10⁻¹⁵）；与阶段四 100 帧 CSV 的 case=C 均值逐位一致（≤1.3×10⁻¹⁵）','mean(power_w)=mean(channel_gain)*1e-3，与 阶段四/…/序列*_ABC功率与形态.csv 的 R3_W/R055_W 均值比较','相对差 ≤1e-12','A','“与阶段四 100 帧均值同源”成立：均值差在 1e-15 量级')
add('F03','慢衰落','平均条件 BER 与无衰落 BER','0.113891/0.158627/0.168543；5.46844e-5/5.49841e-5/5.50597e-5；no_fade 见 CSV','逐帧 mean_ber 相对差 ≤3.2×10⁻¹⁵，逐帧 conditional_ber 复算 |Δ|≤1.1×10⁻¹⁵；no_fade=0.5erfc(1 mW·mean_gain·0.24/(2√2σ)) 相对差 ≤2.7×10⁻¹⁵','0.5*erfc(I1/(2√2σ))，I1=power_on·0.30·0.80；mean 后与 汇总.csv 比较','相对差 ≤1e-12','A','no_fade_ber 的正确口径是“按该种子平均增益的恒定信道”，不是首帧；用首帧会差 1–76%')
add('F04','慢衰落','BER 取值范围','0.55 mm：11.39%–16.85%；3 mm：5.47×10⁻⁵–5.51×10⁻⁵','0.113891–0.168543；5.46844×10⁻⁵–5.50597×10⁻⁵','对 汇总.csv mean_ber 取 min/max','区间端点相对差 ≤1e-12','A','与报告正文取值一致；报告已声明该范围不等于 300 次独立水体试验的置信区间')

add('R01','回归','单抽头无噪声 0/256','0/256','0/256','读取 结果/CIR与OOK最小回归.csv','绝对差 0','A','CSV observed_ber=0，pass=1')
add('R02','回归','单抽头 AWGN 33,380/500,000 与 erfc 解析','33380；theory 0.0668072013；z=-0.13367','observed=0.066760；0.5·erfc(1.5/√2)=0.0668072012688581；z=(0.06676-p)/sqrt(p(1-p)/n)=-0.1336722773','scipy.special.erfc 与手写标准化偏差；与 CSV 三列逐位比较','相对差 ≤1e-12','A','|z|=0.134 远小于冻结协议 awgn_z_limit=4；理论值对应 I1/(2√2σ)=1.5 的合成工况（3σ/2）')
add('R03','回归','CIR 抽头分箱保守性与一阶矩','两项合成到达检验通过','CSV 该行 theory/observed/z 均为 NaN，仅 pass=1','读取 结果/CIR与OOK最小回归.csv；检验细节仅存在于 p5_link.m 的 assert 中','—','B','原始数值（taps 与 known 四元组、一阶矩差）未落盘，无法独立复算；仅能确认脚本含 |tap-known|≤1e-14·syntheticW 与一阶矩 1e-20 的断言')

add('G01','日志','运行日志完整性与判据证据','日志 PASS 记录','R2025a_接收链.log 与 R2025a_接收链_正式.log 均以 MATLAB 错误结束（progress 回调索引、表变量 case 被 MATLAB 改名为合法标识符）；R2025a_接收链_验收.log 记 PASS 且“600 slow-fading points, 706 ordinary analog returns”，706=644+62 与 CSV 一致','逐份读取 日志/*.log','706 = 644+62','A','属修复过程的中间失败记录，最终交付数值来自 _验收 日志；建议保留但同时标注哪份为最终证据，避免误读')

with open(OUT+'/audit_阶段五.csv','w',encoding='utf-8-sig',newline='') as f:
    w=csv.writer(f); w.writerow(H); w.writerows(rows)
from collections import Counter
c=Counter(r[7] for r in rows)
print('rows',len(rows),dict(c))
for r in rows:
    if r[7]!='A': print(r[7],r[0],r[2][:40])
