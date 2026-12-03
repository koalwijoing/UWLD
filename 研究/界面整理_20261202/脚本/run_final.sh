#!/bin/bash
# 最终代码上的全部核对：逐页截图与文字统计、界面核对、历史界面验收脚本（改后与改前）。每项一个 MATLAB 进程。
M=E:/matlab/bin/matlab
D='C:\Users\qq226\AppData\Local\Temp\aud\gui'
cd /c/Users/qq226/AppData/Local/Temp/aud/gui
rm -rf after
$M -batch "cd('$D'); gui_tour('E:\UWLD','$D\after')" > tour_after_console.txt 2>&1
$M -batch "cd('$D'); gui_check" > gui_check_console.txt 2>&1
$M -batch "cd('$D'); run_legacy('after')" > legacy_after_console.txt 2>&1
$M -batch "cd('$D'); run_legacy('before')" > legacy_before_console.txt 2>&1
$M -batch "cd('$D'); probe_malaga('E:\UWLD'); probe_malaga('$D\src_before')" > probe_console.txt 2>&1
echo ALLDONE > final.done
