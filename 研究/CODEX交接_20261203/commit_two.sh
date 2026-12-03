#!/bin/bash
# 分两次提交（由 CODEX 执行）。用户 2026-12-03 选择“分两次提交”，并指定由 CODEX 执行。
#   第 1 次：CODEX 当天的两处修复（定时器播放、按需计算 OOK）。只含 uwld_app.m、uwld_receiver_replay.m、
#           uwld_receiver_session.m 三份文件的 CODEX 版本，由 CODEX修复.diff 写入暂存区。
#   第 2 次：通信设置改动（调制方式、纠错编码、OFDM 基带参数进入案例）。
#           uwld_receiver_replay.m 暂存的是核对过的版本（受校验的 Python 脚本在 CODEX 版本上重建，
#           SHA256 78A20A71…）。工作区里 19:00 以后新加的「停止计算」与进度回调改动不在两次提交内，
#           留在工作区由其作者另行提交；uwld_replay_ook.m、uwld_replay_ook_ldpc.m 同样不动。
# 两次提交都只改暂存区，工作区文件一律不动。每一步先核对前提，任何一项不符就停下，不提交、不推送。
# 不使用 git add -A / git add . / git reset；出错时只用 git restore --staged 撤销本脚本做的暂存。
# 运行：在 Git Bash 中 bash 研究/CODEX交接_20261203/commit_two.sh
set -euo pipefail
cd "${UWLD_ROOT:-/e/UWLD}"
G=/e/Git/cmd/git.exe
H=研究/CODEX交接_20261203
PY=/e/UWOC/uwoc_mie_baseline/.venv/Scripts/python.exe
EXPECT_HEAD=4c274f7
stop() { echo "停止：$*" >&2; exit 1; }
sha() { sha256sum "$1" | cut -c1-64 | tr a-f A-F; }
blob_sha() { $G show ":$1" | sha256sum | cut -c1-64 | tr a-f A-F; }
put_blob() {   # put_blob <文件内容来源> <路径>：把指定内容写入暂存区的 <路径>，不碰工作区
    local id; id=$($G hash-object -w -- "$1")
    $G update-index --cacheinfo "100644,$id,$2"
}

# ---- 前提
[ "$($G rev-parse --short=7 HEAD)" = "$EXPECT_HEAD" ] || stop "HEAD 不是 $EXPECT_HEAD，先查清楚谁提交了什么"
[ -z "$($G diff --cached --name-only)" ] || stop "暂存区不为空"
[ "$(sha $H/CODEX修复.diff)" = "0EC200463B33422E3F4E39800BA1FE835D93D03359A45F5156BF4987A4F9225C" ] || \
    stop "CODEX修复.diff 的 SHA256 与交接说明不符"
declare -A MINE=(   # 第 2 次提交的各文件必须与核对时一致（uwld_receiver_replay.m 另行重建）
  [uwld_link_settings.m]=8B8D30EBAA20837B85183739B1A06A5183942E06EF7FBB3D9FBE850C23299BD9
  [uwld_defaults.m]=A3D8D9D6A5FAE0A84C993FF631F3450589CFB30125339B115B26DC8155E77F5C
  [uwld_modem_format.m]=D67F6B308B3C93B3FE939B84ACA0C33EFEEDD968D4FFC63858C01E46300B46BB
  [uwld_imdd_waveform.m]=3138FB8FD334DCEE8EA2F6DE8745FE217860900E2BB09247565B21D1EBA3A96F
  [uwld_modem_replay.m]=5201A70292AB3DBAE29A2CB0A001F4FDB8B86A80C17EA8B7706E826C4589AC0D
  [uwld_replay_modem.m]=68F1A5CF657DD67DDD9D911355224AA3764177BE05EF1219E6FB56E11F28C7D1
  [uwld_run.m]=4832CD2EAC15F7302326F473F94F293E3F793A2744725872F376CB0D0FE2377A
  [uwld_app.m]=B181E58A2E6501017D6C1D4D3F87E9F6F0184A5B21921477AAF405DBAE54C22D
  [uwld_research_panel.m]=DEA01F42F13D7B0BC4108BCEDE5446BA3D6CBB11A4AF68EC91C406BAC3F9E8B7
  [uwld_parameter_help.m]=B9A66B2B08C86EBB2DD66E991CE6F614D56F9097088E4A23B7389C43CFA19913
  [uwld_parameter_equations.m]=88A69C5EC0D86B7C94FD2A4D989302E51A48240E28E63BC07ACDA4FC869DEE11
  [使用说明.md]=7F97D71B0FD37FEEAD2E1DDA637E4BDFD1B74ACE161C6949D32BC82B721C9278 )
for f in "${!MINE[@]}"; do
    [ "$(sha "$f")" = "${MINE[$f]}" ] || stop "$f 的工作区内容与核对时不同（有人又改过），先查清楚再提交"
done
[ "$(sha uwld_receiver_session.m)" = "2EF7832303DC0667B9BFAE942AA779FB00571B0B4AC4D1DABAA852673FCBD3FC" ] || \
    stop "uwld_receiver_session.m 与 CODEX 版本不同"

# ---- 第 1 次提交：CODEX 版本
declare -A CODEX=(
  [uwld_app.m]=7A996DB1E6D70DD3EFAFE5365C5FF4E960E3BD56A27A17C2067DACA6F22DA5A1
  [uwld_receiver_replay.m]=7147E6A34F59CABAFE1F2D19325F3EF9B46815D9F19BD7BD2CDD96E0D8151905
  [uwld_receiver_session.m]=2EF7832303DC0667B9BFAE942AA779FB00571B0B4AC4D1DABAA852673FCBD3FC )
undo1() { $G restore --staged -- "${!CODEX[@]}"; stop "$1"; }
$G apply --cached $H/CODEX修复.diff
for f in "${!CODEX[@]}"; do
    [ "$(blob_sha "$f")" = "${CODEX[$f]}" ] || undo1 "暂存的 $f 不是 CODEX 版本"
done
staged=$($G diff --cached --name-only | sort | tr '\n' ' ')
[ "$staged" = "uwld_app.m uwld_receiver_replay.m uwld_receiver_session.m " ] || undo1 "暂存区多出了文件：$staged"
$G commit -q -F $H/msg_1_codex.txt
echo "第 1 次提交：$($G log --oneline -1)"

# ---- 第 2 次提交：通信设置
work=$(mktemp -d)
cleanup() { rm -rf "$work"; }
trap cleanup EXIT
$G show HEAD:uwld_receiver_replay.m > "$work/uwld_receiver_replay.m"       # 刚提交的 CODEX 版本
"$PY" $H/rebuild_replay.py "$work/uwld_receiver_replay.m"
[ "$(sha "$work/uwld_receiver_replay.m")" = "78A20A71E4C857FAC0902BEC41F31B1F14CC030BBFBDBD94352B46A0647C90A3" ] || \
    stop "重建的 uwld_receiver_replay.m 与核对过的版本不同"
PATHS=(uwld_link_settings.m uwld_defaults.m uwld_modem_format.m uwld_imdd_waveform.m uwld_modem_replay.m
       uwld_replay_modem.m uwld_run.m uwld_app.m uwld_research_panel.m uwld_parameter_help.m
       uwld_parameter_equations.m 使用说明.md CHANGES.md 研究/研究索引_20261130.md
       研究/通信设置_调制编码基带_20261203 研究/CODEX交接_20261203)
$G add -- "${PATHS[@]}"
put_blob "$work/uwld_receiver_replay.m" uwld_receiver_replay.m
undo2() { $G restore --staged -- "${PATHS[@]}" uwld_receiver_replay.m; stop "$1"; }
for f in "${!MINE[@]}"; do
    [ "$(blob_sha "$f")" = "${MINE[$f]}" ] || undo2 "第 2 次暂存的 $f 与核对时不同"
done
[ "$(blob_sha uwld_receiver_replay.m)" = "78A20A71E4C857FAC0902BEC41F31B1F14CC030BBFBDBD94352B46A0647C90A3" ] || \
    undo2 "暂存的 uwld_receiver_replay.m 不是核对过的版本"
for f in uwld_receiver_session.m uwld_replay_ook.m uwld_replay_ook_ldpc.m; do
    [ -z "$($G diff --cached --name-only -- "$f")" ] || undo2 "$f 不应出现在第 2 次提交"
done
$G -c core.quotepath=false diff --cached --stat=120 | tail -n 3
$G commit -q -F $H/msg_2_comm.txt
echo "第 2 次提交：$($G log --oneline -1)"

# ---- 结果
echo "=== 剩余未提交（其他会话或 CODEX 之后的改动，以及他人的未跟踪文件）"
$G -c core.quotepath=false status --short
echo "未推送：$($G rev-list --count origin/main..HEAD) 个提交。按用户规则，不推送。"
