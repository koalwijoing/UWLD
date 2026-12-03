#!/bin/bash
# Each failing acceptance script in its own MATLAB process, on the changed tree T and on the
# before-change tree TB (HEAD 4c274f7 + CODEX's uncommitted edits). The two trees run in parallel.
M=/e/matlab/bin/matlab
D='C:/Users/qq226/AppData/Local/Temp/aud/link'
cd /c/Users/qq226/AppData/Local/Temp/aud/link
run_tree() {
    local t=$1
    local W="C:\\Users\\qq226\\AppData\\Local\\Temp\\aud\\link\\$t"
    mkdir -p "$t/regress_out"
    $M -batch "run_one('$W','verify_protected_receiver','gui')" -sd "$D" > "iso_${t}_protected.log" 2>&1
    $M -batch "run_one('$W','frame_check','$W','$W\\regress_out')" -sd "$D" > "iso_${t}_frame_check.log" 2>&1
    $M -batch "run_one('$W','frame_gui','$W','$W\\regress_out')" -sd "$D" > "iso_${t}_frame_gui.log" 2>&1
    $M -batch "run_one('$W','frame_gui6f','$W')" -sd "$D" > "iso_${t}_frame_gui6f.log" 2>&1
    touch "iso_${t}.done"
}
rm -f iso_*.log iso_*.done
run_tree T &
run_tree TB &
wait
echo ALL > iso.done
