#!/bin/bash
# Build the code tree of commit 1 (HEAD + 12-01 halo integration) in a temporary index, then export
# T0 = HEAD, T1 = commit 1, T2 = commit 2 (= work-tree code) as minimal code trees for testing:
# top-level files and 参数/ from each tree, an empty 缓存/, junctions to the large data folders the
# acceptance scripts read, and copies of the acceptance scripts (outputs go to the copies).
set -e
cd /e/UWLD
G=/e/Git/cmd/git.exe
T=/c/Users/qq226/AppData/Local/Temp/aud/commit2
W='C:\Users\qq226\AppData\Local\Temp\aud\commit2'
HALO="uwld_camera_model.m uwld_halo_frame.m uwld_run.m uwld_defaults.m uwld_version_stamp.m uwld_load_results.m \
uwld_import_python.m uwld_tracking.m uwld_view_reference.m uwld_centered_aperture_power.m uwld_compare_tracking.m \
uwld_guarded_scores.m uwld_protected_receiver_stream.m uwld_export_dataset.m"
export GIT_INDEX_FILE=$T/code.index
rm -f "$GIT_INDEX_FILE"
$G read-tree HEAD
put() { $G update-index --add --cacheinfo "100644,$($G hash-object -w "$1"),$2"; }
$G add -- $HALO 研究/生产光晕与真值修正方案_20261201
put "$T/c1/uwld_app.m" uwld_app.m
put "$T/c1/使用说明.md" 使用说明.md
t1code=$($G write-tree)
unset GIT_INDEX_FILE
rm -f "$T/code.index"
echo "$t1code" > "$T/t1code.txt"
echo "commit-1 code tree $t1code"
$G -c core.quotepath=false diff --stat=150 HEAD "$t1code" | tail -n 25

for n in 0 1 2; do
    rm -rf "$T/T$n"; mkdir -p "$T/T$n/缓存" "$T/T$n/研究/生产光晕与真值修正方案_20261201/接入验收"
done
$G archive HEAD -- ':(glob)*.m' 参数 | tar -x -C "$T/T0"
$G archive "$t1code" -- ':(glob)*.m' 参数 | tar -x -C "$T/T1"
cp ./*.m "$T/T2/"; cp -r 参数 "$T/T2/"
A=研究/生产光晕与真值修正方案_20261201/接入验收
for n in 0 1 2; do
    cmd //c mklink //J "$W\\T$n\\结果" 'E:\UWLD\结果' > /dev/null
    cmd //c mklink //J "$W\\T$n\\研究\\5m与10m同条件验证_20261127" 'E:\UWLD\研究\5m与10m同条件验证_20261127' > /dev/null
    cmd //c mklink //J "$W\\T$n\\研究\\动态散射阶段四短序列_20261129" 'E:\UWLD\研究\动态散射阶段四短序列_20261129' > /dev/null
    cp $A/verify_comoving_legacy.m $A/verify_comoving_integration.m $A/verify_comoving_gui.m $A/旧口径冻结输出.mat "$T/T$n/$A/"
    cp 研究/verify_gui_20261127.m "$T/T$n/研究/"
done
for n in 0 1 2; do
    printf "T%s: %s top-level .m, halo_frame %s, 参数 %s files\n" $n "$(ls "$T/T$n"/*.m | wc -l)" \
        "$(test -f "$T/T$n/uwld_halo_frame.m" && echo yes || echo no)" "$(find "$T/T$n/参数" -type f | wc -l)"
done
echo "T1 vs work tree, top-level .m files that differ (expected: GUI files only):"
for f in "$T"/T1/*.m; do b=$(basename "$f"); cmp -s "$f" "$b" || echo "  $b"; done
echo "T1 uwld_app.m sha $(sha256sum "$T/T1/uwld_app.m" | cut -c1-16)"
