#!/bin/bash
# Sequential MATLAB runs, one process each; a crash at MATLAB exit must not stop the chain.
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud
cd /c/Users/qq226/AppData/Local/Temp/aud/mbps
$M -batch "cd('$D/speed'); prod_smoke" > smoke_lf_console.txt 2>&1
$M -batch "cd('$D/mbps'); verify_mbps" > verify_console.txt 2>&1
for m in u50old u100 ldpc100 session100; do
  $M -batch "cd('$D/mbps'); time_mbps('$m')" > time_${m}_console.txt 2>&1
done
echo ALLDONE > run_all.done
