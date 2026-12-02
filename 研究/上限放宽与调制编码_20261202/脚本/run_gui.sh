#!/bin/bash
M=/e/matlab/bin/matlab
D=C:/Users/qq226/AppData/Local/Temp/aud/modem
cd /c/Users/qq226/AppData/Local/Temp/aud/modem
$M -batch "cd('$D'); modem_gui" > modem_gui_console.txt 2>&1
echo ALLDONE > run_gui.done
