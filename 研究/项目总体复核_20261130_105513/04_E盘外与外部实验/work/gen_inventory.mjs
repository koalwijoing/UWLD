
import fs from "node:fs";
import path from "node:path";
const OUT = "E:/UWLD/研究/项目总体复核_20261130_105513/04_E盘外与外部实验";
const WORK = path.join(OUT, "work");
const all = [];
for (const k of ["A_10m","A_codereview","A_backup","A_layers","A_round2","A_gauss","B_UWOC","C_fund","C_xiangmu"])
  all.push(...JSON.parse(fs.readFileSync(path.join(WORK, "scan_" + k + ".json"), "utf8")));
const norm = (x) => x.replace(/\\/g, "/");
const isReport = (n) => /\.(md|docx|pdf)$/i.test(n) || /(报告|验收|复核|审计|说明|协议|方案|成果|总结|READM)/i.test(n);
const isManifest = (n) => /\.(csv|json)$/i.test(n) && /(SHA256|sha256|manifest|delivery|清单|校验|validation)/i.test(n);
const isLog = (n) => /\.(log|txt)$/i.test(n) && /(log|日志|运行|复核|检查|核验)/i.test(n);
const LOGDIR = new RegExp("[\\\\/](logs|日志)[\\\\/]", "i");

const defs = [
["A","E:/UWLD_10m散射光晕验证_20261126","E盘根·项目外实验归档（10m散射光晕）","rec"],
["A","E:/UWLD_10m散射光晕验证_20261126/历史重分析","子目录·历史重分析","rec"],
["A","E:/UWLD_10m散射光晕验证_20261126/接收链配对回放_20261127","子目录·接收链配对回放","rec"],
["A","E:/UWLD_10m散射光晕验证_20261126/正式验证_20261127","子目录·正式验证（384种子）","rec"],
["A","E:/UWLD_代码审查_20261126","E盘根·代码审查与整改交付","rec"],
["A","E:/UWLD_代码审查_20261126/audit","子目录·审查记录","rec"],
["A","E:/UWLD_代码审查_20261126/baseline","子目录·整改前冷备份","rec"],
["A","E:/UWLD_代码审查_20261126/phase2","子目录·第二轮整改源码与证据","rec"],
["A","E:/UWLD_代码审查_20261126/reference","子目录·参考副本","rec"],
["A","E:/UWLD_代码审查_20261126/整改版","子目录·整改版工程","rec"],
["A","E:/UWLD_合并前备份_20261127","E盘根·合入主工程前完整备份","rec"],
["A","E:/UWLD_合并前备份_20261127/参数","子目录·参数","rec"],
["A","E:/UWLD_合并前备份_20261127/数据集","子目录·数据集","rec"],
["A","E:/UWLD_合并前备份_20261127/结果","子目录·结果","rec"],
["A","E:/UWLD_合并前备份_20261127/缓存","子目录·缓存","rec"],
["A","E:/UWLD_末端散射分层_20261126","E盘根·10m末端首次碰撞分层","rec"],
["A","E:/UWLD_末端散射分层_20261126/results","子目录·分层结果","rec"],
["A","E:/UWLD_第二轮技术验收_20261126","E盘根·第二轮独立技术验收","rec"],
["A","E:/UWLD_第二轮技术验收_20261126/evidence","子目录·验收证据","rec"],
["A","E:/UWLD_高斯单次散射_20261126","E盘根·10m高斯单次散射独立参考","rec"],
["A","E:/UWLD_高斯单次散射_20261126/results","子目录·高斯参考结果","rec"],
["B","E:/UWOC/uwoc_joint_channel","UWOC工作区·联合信道主工程（根层文件）","direct"],
["B","E:/UWOC/uwoc_joint_channel/stage2_mie","UWOC阶段·2 Mie散射","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage3_components","UWOC阶段·3 分分量模型","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage4_nee","UWOC阶段·4 NEE估计","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage5_fine_joint","UWOC阶段·5 精细联合","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6a_5m_baseline","UWOC阶段·6A 5m基线","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6b_supplement","UWOC阶段·6B低频补充","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6b_turbulence","UWOC阶段·6B湍流","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6c_mie_nee","UWOC阶段·6C Mie+NEE","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6d_dynamic_joint","UWOC阶段·6D动态联合","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6e_low_frequency","UWOC阶段·6E低频子谐波","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint","UWOC阶段·6F低频联合","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6g_dynamic_scattering","UWOC阶段·6G动态散射原型","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6g_flight_stratification","UWOC阶段·6G自由程分层","rec"],
["B","E:/UWOC/uwoc_joint_channel/stage6g_supplement","UWOC阶段·6G灵敏度补充","rec"],
["B","E:/UWOC/uwoc_mie_baseline","UWOC工作区·Mie基线（Python）","rec"],
["B","E:/UWOC/uwoc_dynamic_turbulence","UWOC工作区·动态湍流（Python）","rec"],
["B","E:/UWOC/legacy_matlab","UWOC工作区·legacy MATLAB","rec"],
["B","E:/UWOC/literature","UWOC工作区·文献","rec"],
["B","E:/UWOC/OOK接收噪声和误码率计算","UWOC工作区·OOK噪声与BER","rec"],
["B","E:/UWOC/光斑预处理质心检测","UWOC工作区·光斑预处理/质心检测","rec"],
["B","E:/UWOC/动态湍流光斑变化孔径接收功率","UWOC工作区·动态湍流孔径功率","rec"],
["B","E:/UWOC/散射与光OFDM","UWOC工作区·散射与光OFDM","rec"],
["B","E:/UWOC/.setup","UWOC工作区·环境配置","rec"],
["B","E:/UWOC/.vscode","UWOC工作区·VSCode配置","rec"],
["C","C:/Users/qq226/Desktop/基金","E盘外·项目文档根（根层文件）","direct"],
["C","C:/Users/qq226/Desktop/基金/tmp","E盘外·复核脚本与日志","rec"],
["C","C:/Users/qq226/Desktop/基金/uwoc_mie_baseline","E盘外·UWOC副本（含.venv）","rec"],
["C","C:/Users/qq226/Desktop/基金/组会报告","E盘外·组会报告与图","rec"],
["C","C:/Users/qq226/Desktop/xiangmu","E盘外·其他项目（慧目智行）","rec"]
];
const special = {
 "E:/UWLD_10m散射光晕验证_20261126":"含子目录合计；3个子目录分列于下",
 "E:/UWLD_代码审查_20261126":"含子目录合计；5个子目录分列于下",
 "E:/UWLD_合并前备份_20261127":"含子目录合计；4个子目录分列于下",
 "E:/UWOC/uwoc_joint_channel":"仅根层文件；另含14个stage子目录（合计6788文件/32.4GB，分列于下）",
 "C:/Users/qq226/Desktop/基金":"仅根层文件；另含tmp/uwoc_mie_baseline/组会报告（分列于下）"
};
const out = [["area","path","kind","files","size_mb","last_write","has_report","has_manifest","has_logs","notes"]];
for (const [area, p, desc, mode] of defs) {
  const base = norm(p).replace(new RegExp("/$"), "");
  const pool = all.filter((r) => {
    const n = norm(r.p);
    if (!n.startsWith(base + "/")) return false;
    if (mode === "rec") return true;
    return !n.slice(base.length + 1).includes("/");
  });
  let bytes = 0, newest = 0;
  for (const r of pool) { bytes += r.s; if (r.m > newest) newest = r.m; }
  const rel = (r) => norm(r.p).slice(base.length + 1);
  const nrep = pool.filter((r) => isReport(r.p)).length;
  const nman = pool.filter((r) => isManifest(r.p)).length;
  const nlog = pool.filter((r) => isLog(r.p) || LOGDIR.test(r.p)).length;
  const lw = newest ? new Date(newest + 28800000).toISOString().slice(0, 19).replace("T", " ") : "";
  const notable = pool.filter((r) => !rel(r).includes("/")).filter((r) => /\.(md|log|json|csv)$/i.test(r.p) && !/SHA256/.test(r.p)).map((r) => path.basename(r.p)).slice(0, 5).join("; ");
  const ext = {};
  for (const r of pool) { const mm = r.p.match(/\.[A-Za-z0-9]+$/); const e = mm ? mm[0].toLowerCase() : "none"; ext[e] = (ext[e] || 0) + 1; }
  const extTop = Object.entries(ext).sort((a, b) => b[1] - a[1]).slice(0, 4).map(([e, n]) => e + "×" + n).join(",");
  const subs = [...new Set(pool.filter((r) => rel(r).includes("/")).map((r) => rel(r).split("/")[0]))];
  const note = [special[p] || "", notable ? "明面:" + notable : "", extTop ? "类型:" + extTop : "", subs.length ? "子目录:" + subs.slice(0, 7).join("/") + (subs.length > 7 ? "…" : "") : ""].filter(Boolean).join("；");
  out.push([area, p, desc, String(pool.length), (bytes / 1048576).toFixed(2), lw, nrep ? "Y(" + nrep + ")" : "N", nman ? "Y(" + nman + ")" : "N", nlog ? "Y(" + nlog + ")" : "N", note]);
}
const csv = out.map((r) => r.map((c) => (/[",\n]/.test(c) ? '"' + c.replace(new RegExp('"', "g"), '""') + '"' : c)).join(",")).join("\r\n");
fs.writeFileSync(path.join(OUT, "inventory_external.csv"), "\uFEFF" + csv);
console.log("rows:", out.length - 1);
console.log(out.slice(1, 4).map((r) => r.join(" | ")).join("\n"));
