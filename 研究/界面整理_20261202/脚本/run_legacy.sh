#!/bin/bash
cd /c/Users/qq226/AppData/Local/Temp/aud/gui
E:/matlab/bin/matlab -batch "cd('C:\Users\qq226\AppData\Local\Temp\aud\gui'); run_legacy('after')" > legacy_after_console.txt 2>&1
E:/matlab/bin/matlab -batch "cd('C:\Users\qq226\AppData\Local\Temp\aud\gui'); run_legacy('before')" > legacy_before_console.txt 2>&1
echo ALLDONE > legacy.done
