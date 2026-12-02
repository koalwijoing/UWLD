#!/bin/bash
# One MATLAB process per check; a crash at MATLAB exit must not stop the chain.
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud/modem
cd /c/Users/qq226/AppData/Local/Temp/aud/modem
for s in modem_theory modem_codes limits_check modem_gui; do
  $M -batch "cd('$D'); $s" > ${s}_console.txt 2>&1
done
echo ALLDONE > run_modem.done
