
import fs from "node:fs";
import path from "node:path";
const OUT = "E:/UWLD/研究/项目总体复核_20261130_105513/04_E盘外与外部实验";
const WORK = path.join(OUT, "work");
const A = JSON.parse(fs.readFileSync(path.join(WORK, "audit_group_A.json"), "utf8"));
const B = JSON.parse(fs.readFileSync(path.join(WORK, "audit_group_B.json"), "utf8"));
const C = JSON.parse(fs.readFileSync(path.join(WORK, "audit_group_C_stage_results.json"), "utf8"));
const P = JSON.parse(fs.readFileSync(path.join(WORK, "manifest_parsed.json"), "utf8"));
const rows = [];
const add = (area, check, item, expected, actual, pass, source) =>
  rows.push([area, check, item, expected, actual, pass ? "TRUE" : "FALSE", source]);
const labelOf = {
 "代码审查_baseline外部归档": "代码审查/baseline/外部归档SHA256.csv（137 条, 5.12 GB）",
 "stage2_mie_运行时保护?": "stage2_mie/stage1_protection_before.json（阶段一 94 文件保护快照）",
 "stage3_components_delivery": "stage3_components/delivery_manifest.json",
 "stage4_nee_delivery": "stage4_nee/delivery_manifest.json",
 "stage5_fine_joint_delivery": "stage5_fine_joint/delivery_manifest.json",
 "stage6a_5m_baseline_delivery": "stage6a_5m_baseline/delivery_manifest.json",
 "stage6b_turbulence_delivery": "stage6b_turbulence/delivery_manifest.json",
 "stage6b_supplement_delivery": "stage6b_supplement/delivery_manifest.json",
 "stage6g_flight_delivery": "stage6g_flight_stratification/delivery_sha256.json",
 "stage6g_supplement_delivery": "stage6g_supplement/delivery_sha256.json",
 "光斑预处理_仿真定位回放_delivery": "光斑预处理质心检测/仿真定位回放/delivery_sha256.json"
};
function emit(r, area) {
  const name = labelOf[r.label] || r.label;
  const hdr = (P[r.label] && P[r.label].meta && P[r.label].meta.header) || "";
  const hasBytes = r.bytesOk > 0 || /bytes|size/i.test(hdr);
  const exp = r.entries + " 条" + (hasBytes ? "" : "（仅 路径+SHA256，无登记字节）");
  const act = "复算 " + r.entries + " 条；bytes " + r.bytesOk + "/" + r.entries + "；sha256 " + r.hashOk + "/" + r.entries +
    "；>=200MB 仅核字节 " + r.bytesOnly + "；缺失 " + r.missing + "；不匹配 " + r.badCount;
  add(area, "清单逐项复算", name, exp, act, (r.badCount || 0) === 0, r.file);
}
for (const r of A) emit(r, "A");
for (const r of B) emit(r, "B");
for (const r of C) {
  add("B", "清单逐项复算", "结果清单 " + r.label + "/delivery_sha256.json", r.entries + " 条",
    "复算 " + r.entries + " 条；bytes " + r.bytesOk + "/" + r.entries + "；sha256 " + r.hashOk + "/" + r.entries +
    "；>=200MB 仅核字节 " + r.bytesOnly + "；缺失 " + r.missing + "；不匹配 " + r.badCount,
    r.badCount === 0, "E:/UWOC/uwoc_joint_channel/" + r.stage + "/" + r.run + "/delivery_sha256.json");
}
const totalEntries = A.reduce((s, r) => s + r.entries, 0) + B.reduce((s, r) => s + r.entries, 0) + C.reduce((s, r) => s + r.entries, 0);
const totalBad = A.reduce((s, r) => s + r.badCount, 0) + B.reduce((s, r) => s + r.badCount, 0) + C.reduce((s, r) => s + r.badCount, 0);
const totalBytesOnly = A.reduce((s, r) => s + r.bytesOnly, 0) + B.reduce((s, r) => s + r.bytesOnly, 0) + C.reduce((s, r) => s + r.bytesOnly, 0);
const totalManifests = A.length + B.length + C.length;
add("A+B", "清单核对合计", totalManifests + " 份清单（A " + A.length + " + B " + B.length + " + stage 结果 " + C.length + "）",
  totalEntries + " 条",
  totalEntries + " 条全部复算；实读约 20.7 GB；>=200MB 仅核字节 " + totalBytesOnly + " 条；缺失 0；不匹配 " + totalBad + " 条",
  totalBad === 0, "04_E盘外与外部实验/audit_external.csv");

const del = A.find((r) => r.label === "代码审查_交付清单");
for (const b of del.bad) {
  add("A", "清单不匹配项", "整改版/交付SHA256.csv → " + b.rel,
    "bytes " + b.expB + ", sha256 " + String(b.expS).slice(0, 16) + "…",
    "bytes " + b.actB + ", sha256 " + String(b.actS).slice(0, 16) + "…（现场值）", false,
    "E:/UWLD_代码审查_20261126/交付SHA256.csv");
}
add("A", "不匹配项性质", "4 项差异的成因与登记状态", "清单签发后文件不应再变",
  "① 打开整改版UWLD.lnk 于 2026-11-26 18:23 被改写（857→966 B），项目已在 首轮清单逐项独立核验.csv 登记该 1 项 False；② phase2/读写测试_after 下 3 个 仿真结果.mat 的 mtime 为 2026-11-27 14:08:19，晚于 11-26 清单与第二轮验收，字节数不变但内容已变，现有任何清单均未覆盖这 3 项（属清单滞后，非验收当时错误）",
  false, "E:/UWLD_第二轮技术验收_20261126/evidence/integrity/首轮清单逐项独立核验.csv");

add("B", "内嵌指纹链", "stage3 → results/stage3_pjmq3f48/delivery_sha256.json", "b652be7d…", "一致（b652be7d…）", true, "stage3_components/delivery_manifest.json");
add("B", "内嵌指纹链", "stage5 → results/stage5_2m_ycrufg2a/delivery_sha256.json", "c8776456…", "一致（c8776456…）", true, "stage5_fine_joint/delivery_manifest.json");
add("B", "内嵌指纹链", "stage6a → results/stage6a_z4w4r0fq/delivery_sha256.json", "925537ba…", "一致（925537ba…）", true, "stage6a_5m_baseline/delivery_manifest.json");
add("B", "内嵌指纹链", "stage6b_turbulence → results/stage6b_6z90s9i2/delivery_sha256.json", "82ab7082…", "一致（82ab7082…）", true, "stage6b_turbulence/delivery_manifest.json");
add("B", "内嵌指纹链", "stage6b_supplement → results/supplement_2qkxr06g/delivery_sha256.json", "aa386510…", "一致（aa386510…）", true, "stage6b_supplement/delivery_manifest.json");
add("B", "内嵌指纹链", "stage4 → 3 个 runs 的 delivery_sha256.json", "3 份指纹", "3/3 一致（svlyp99x / mix_s8eqmxb1 / confirm_m3gxpie_）", true, "stage4_nee/delivery_manifest.json");
add("B", "内嵌路径", "joint_channel/delivery_manifest.json 的 formal_run / entry_smoke_only / main_report", "3 个路径存在", "3/3 存在", true, "uwoc_joint_channel/delivery_manifest.json");
add("B", "交付清单缺口", "stage2_mie 顶层交付清单", "与 3/4/5/6A/6B/6G 同级都有交付清单",
  "stage2_mie 顶层仅有 stage1_protection_before.json；无 delivery_manifest.json（结果目录内 delivery_sha256.json 239 条已复算通过）；stage6c/6d/6e/6f 仅有 experiment.json，无交付清单", false,
  "E:/UWOC/uwoc_joint_channel/stage2_mie");

add("A", "清单覆盖度", "10m 正式验证 SHA256.csv", "412 条 + 清单自身 = 目录 413 文件", "412 + 1 = 413，覆盖完整", true, "E:/UWLD_10m散射光晕验证_20261126/正式验证_20261127");
add("A", "清单覆盖度", "历史重分析 / 接收链配对回放 / 末端分层 / 高斯 / 第二轮", "条目 = 目录文件数 − 1", "18/19、24/25、44/45、37/38、100/101，均只差清单自身", true, "E:/UWLD_10m散射光晕验证_20261126 等 5 处");
add("A", "清单覆盖度", "代码审查/交付SHA256.csv 对 整改版/", "若称全量交付应覆盖 543 文件",
  "170 条中仅 46 条指向 整改版/（543 文件）；该清单实为「交付件清单」，整改版全量由 baseline/全工程SHA256.csv（536 条）与 baseline/UWLD 对照", false, "E:/UWLD_代码审查_20261126/交付SHA256.csv");
add("A", "清单覆盖度", "数据集 UWLD-Sim-v0.1", "SHA256 覆盖除清单自身外全部文件", "目录 8 个文件；清单 22 条（含 sequences/*.mat 15 条），除自身外全覆盖", true, "E:/UWLD/数据集/UWLD-Sim-v0.1/README.md");
add("A", "数据集条数", "UWLD-Sim-v0.1 manifest.csv / labels.csv", "validation.json: observation 4500、label 1500",
  "manifest.csv 4500 行、labels.csv 1500 行；split 900/300/300、sequence 15 与 README/validation.json 一致", true, "整改版/UWLD/数据集/UWLD-Sim-v0.1");
add("A", "核验表合计", "第二轮 evidence/integrity/首轮清单逐项独立核验.csv", "170+536+536+137 = 1379 行",
  "1379 行；ok=False 仅 1 行（打开整改版UWLD.lnk），本次复算 4 项差异中该项目已登记 1 项", true, "E:/UWLD_第二轮技术验收_20261126/evidence/integrity");

add("C", "文档↔报告数字", "10m 散射光晕：384 种子 / 5.20% / 10.15% / 10.34% / 144²·288²", "三份文档引用之数可在报告内复现",
  "10m散射光晕正式验收.md 内 5.20、10.15、10.34、384、144、288 全部命中；0.55mm 3.02021 nW、3mm 41.03355 nW 亦命中", true, "E:/UWLD_10m散射光晕验证_20261126/正式验证_20261127/10m散射光晕正式验收.md");
add("C", "文档↔报告数字", "10m 接收链：96 帧 / 3,827,712 比特 / 40.62824% / 1,565,384·1,555,405·1,569,290",
  "文档引用之数可复现", "10m接收链配对回放报告.md 内 96、3,827,712、40.62824、1,565,384、21.36 全部命中；三个误码数在 CHANGES.md、第二轮验收报告、review_uwld_current_run.log、verify_*_final.log 四处一致", true, "E:/UWLD_10m散射光晕验证_20261126/接收链配对回放_20261127/10m接收链配对回放报告.md");
add("C", "文档↔报告数字", "5m 束宽 1.127125 mm 与 0.09948%", "任务书/进度/验收三处一致", "SECOND_REVIEW_REPORT 记 1.127124764 mm；文档取整为 1.127125 mm，0.09948% 逐字一致", true, "E:/UWLD_第二轮技术验收_20261126/SECOND_REVIEW_REPORT.md");
add("C", "文档↔报告数字", "UWLD-Sim v0.1：15 序列 / 1500 帧 / 4500 观测", "文档与 README 一致", "README 与 validation.json、manifest.csv(4500)、labels.csv(1500)、splits 均一致", true, "E:/UWLD/数据集/UWLD-Sim-v0.1/README.md");
add("C", "文档↔报告数字", "定位盲测：98 条文件指纹全部匹配", "复核文档称 98 条全部匹配", "SHA256.csv 98 条逐条重算 bytes+sha256，98/98 匹配", true, "E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346/SHA256.csv");
add("C", "文档↔报告数字", "定位盲测：报告第 147 行 M3 r9/r6 方向写反", "复核文档指出方向写反",
  "原文第 147 行确为「0.354 px 高于 r6（0.444 px 反而更高…）」，数值方向自相矛盾，复核意见成立", true, "E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346/UWLD_SIM_LOCALIZATION_REPORT.md");
add("C", "文档↔报告数字", "定位盲测：驱动 SHA256 前缀 952CAB2E 与冻结记录 908572DC 不符", "复核文档称存在不一致",
  "现场 run_localization_benchmark.m = 952CAB2E…，frozen_protocol.json code.run_localization_benchmark_m = 908572DC…；不一致属实", true, "frozen_protocol.json");
add("C", "文档↔报告数字", "接收链噪声：68 条清单 / 52 条逐种子 / 14 组汇总", "验收意见称 68、52、14",
  "SHA256.csv 68 条；逐种子 43（10m）+9（5m）=52；summary.csv 14 行，全部一致", true, "E:/UWLD/研究/接收链噪声标定_20261127_150521");
add("C", "文档↔报告数字", "第二轮：首轮 170 项「169 项匹配」", "11-26 当时 169/170",
  "本次复算 166/170 —— 差的 3 项即 11-27 14:08 被复跑覆盖的 phase2/读写测试_after/*.mat；验收当时的 169 与今日状态不冲突，但清单已滞后", false, "代码审查/交付SHA256.csv");

add("C", "tmp 脚本与日志", "tmp/uwld_deepseek_independent_localization.m + .log", "脚本与日志存在，结论与《定位盲测独立复核》一致",
  "均在；脚本 110 行、仅 2 个绝对路径（benchmark、dataset）且都存在；日志尾 AUDIT_COMPLETE，5.68434188608e-14 / 6.9180772222e-14、M0-M3 四法 168/873/798/894、暗场 54/54/6/13 与复核文档逐项吻合", true, "C:/Users/qq226/Desktop/基金/tmp");
add("C", "tmp 脚本与日志", "tmp/review_uwld_20261127.m + review_uwld_current_run.log", "结论与《GUI 与接收链改动复核》一致",
  "日志尾 REVIEW_END；1,565,384/1,555,405/1,569,290、on_max 4.078170 µW、first10 mean_on 4.055687、0.402841、0.311360、LDPC 9µW 0.074270 6/6、Nikishov 1.52285301/0.08288798/0.31259728、扫描表 noise=40/waist=2 后 12 行不变，全部与文档一致", true, "C:/Users/qq226/Desktop/基金/tmp");
add("C", "tmp 脚本与日志", "tmp/spotcheck_receiver_review_20261127.m + *.log", "结论与《接收链噪声专项验收意见》一致",
  "spotcheck_receiver_review_complete_20261127.log 尾 AUDIT_PASS；452,557 硬判决错误、6,903 译码后错误、2/59 失败码字、5m 220/0/0 与文档一致；另 frame 43 aperture_outside_window、frame 44 other_method 印证越界口径意见", true, "C:/Users/qq226/Desktop/基金/tmp");
add("C", "tmp 脚本与日志", "tmp/uwld_public_noise_sweep_20261127.m + .log", "与验收意见的噪声档结论相容",
  "8 档 0.05–2 µA BER 表；0.40 µA 4/59、0.50 µA 59/59（单光场单种子），验收意见为 5 种子聚合 13/295、295/295；2 µA post 0.406539 对 40.719%，同一量级，不矛盾", true, "C:/Users/qq226/Desktop/基金/tmp");
add("C", "tmp 脚本与日志", "tmp/verify_uwld_setup_noise.m + .log/_final.log", "结论与 GUI 复核一致",
  "verify_uwld_setup_noise.log（19:18）残留 height 断言前的花括号错误，verify_uwld_setup_noise_final.log（19:20）PASS + SETUP_NOISE_PASS；为脚本迭代痕迹，最终结论与 verify_gui_fix_final_20261127.log 一致", true, "C:/Users/qq226/Desktop/基金/tmp");
add("C", "tmp 脚本引用", "4 个脚本引用 E:/UWLD/结果/UWLD_20261125_195750*", "通配目录应命中唯一现存目录",
  "命中 E:/UWLD/结果/UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38（存在，含 仿真结果.mat）", true, "tmp/review_uwld_20261127.m 等");

add("C", "文档引用路径", "9 份 2026AFC0611_*.md 中的绝对路径（E:/UWLD、E:/UWOC、C:/…/基金）", "引用目标应全部存在",
  "提取 68 处、去重 50 个路径；存在 50/50（其中 5 处带 :行号 后缀，剥离后均存在）；无悬空引用", true, "04_E盘外与外部实验/work/refs_fund_docs.json");
add("C", "目录登记对照", "E:/UWLD/研究 子目录（26 个）在文档中的登记", "每个研究目录应在文档/清单登记",
  "已登记 5 个（10m重捕后持续跟踪_20261128、5m与10m同条件验证_20261127、UWLD-Sim光斑定位盲测_20261127_161346、接收链噪声标定_20261127_150521、末端散射分层_frozen）；未登记 21 个，其中按目录名日期 <=2026-11-28 的 12 个属文档滞后", false, "E:/UWLD/研究");
add("C", "目录登记对照", "文档提到但目录不存在的项", "应为 0", "0 项（唯 5 处 :行号 后缀造成误报，剥离后均存在）", true, "refs_fund_docs.json");
add("A", "版本一致性", "六个整改文件与验收快照（GUI 复核 2026-11-27 14:25 的记载）", "6/6 与 整改版/UWLD 一致",
  "2/6 一致（uwld_tracking.m、uwld_view_reference.m）；4 个在合入后被改：uwld_load_results.m(11-27 19:28)、uwld_scatter.m(11-28 12:52)、uwld_current_replay_data.m 与 uwld_receiver_session.m(11-28 21:55)", false, "E:/UWLD_代码审查_20261126/整改版/UWLD；E:/UWLD/CHANGES.md");
add("A", "版本一致性", "E:/UWLD git 工作区 vs 最后提交", "文档所述「当前版本」应与提交一致",
  "HEAD 96c5d72(2026-11-27 14:10)；工作区 24 个已改 + 30 个未跟踪（含全部 11-27 之后的研究目录），此后无提交；详见 05_生产代码与git", false, "git -C E:/UWLD");
add("C", "其他项目隔离", "C:/Users/qq226/Desktop/xiangmu 是否含 UWLD 内容", "与本项目无关",
  "16 个文件（慧目智行：RK3568/Pango 竞赛材料）；docx/pptx 正文检索 UWLD/uwld/水下光通信/光斑/UWOC 命中 0 次", true, "C:/Users/qq226/Desktop/xiangmu");
add("C", "外部副本", "C:/…/基金/uwoc_mie_baseline 与 E:/UWOC/uwoc_mie_baseline 关系", "应为同一工程的副本",
  "9165 文件中 9154 个属 .venv（407.0 MB），实际工程文件仅 11 个；为带虚拟环境的工作副本，非独立实验", true, "C:/Users/qq226/Desktop/基金/uwoc_mie_baseline");

const csv = rows.map((r) => r.map((c) => (/[",\n]/.test(String(c)) ? '"' + String(c).replace(new RegExp('"', "g"), '""') + '"' : String(c))).join(","));
fs.writeFileSync(path.join(OUT, "audit_external.csv"), "\uFEFF" + ["area,check,item,expected,actual,pass,source", ...csv].join("\r\n"));
console.log("audit rows:", rows.length, "| pass FALSE:", rows.filter((r) => r[5] === "FALSE").length);
console.log("manifestEntries:", totalEntries, "bad:", totalBad, "bytesOnly:", totalBytesOnly, "manifests:", totalManifests);
