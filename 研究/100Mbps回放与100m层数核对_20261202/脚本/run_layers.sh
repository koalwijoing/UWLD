#!/bin/bash
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud
cd /c/Users/qq226/AppData/Local/Temp/aud/mbps
$M -batch "cd('$D/mbps'); cir_check" > cir_console.txt 2>&1
$M -batch "cd('$D/mbps'); layer_check" > layer_console.txt 2>&1
echo ALLDONE > run_layers.done
