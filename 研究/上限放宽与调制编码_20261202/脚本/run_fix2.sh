#!/bin/bash
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud/modem
cd /c/Users/qq226/AppData/Local/Temp/aud/modem
for s in modem_codes modem_noclip; do
  $M -batch "cd('$D'); $s" > ${s}_console.txt 2>&1
done
echo ALLDONE > run_fix2.done
