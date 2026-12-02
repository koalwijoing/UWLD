#!/bin/bash
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud
cd /c/Users/qq226/AppData/Local/Temp/aud/mbps
$M -batch "cd('$D/mbps'); verify_mbps" > verify_console.txt 2>&1
$M -batch "cd('$D/mbps'); time_mbps('ldpc100')" > time_ldpc100_console.txt 2>&1
echo ALLDONE > run_fix.done
