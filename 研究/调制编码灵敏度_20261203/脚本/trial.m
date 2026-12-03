% Trial: a few curves to calibrate run time and check the search.
root = 'E:/UWLD';
out = 'C:/Users/qq226/AppData/Local/Temp/aud/sens/trial';
for pick = ["OOK None post","16-PPM LDPC post","DCO-OFDM-16QAM Turbo post","8-PAM RS post","4-PPM Turbo pre"]
    sensitivity_sweep(root,char(out),"physical",pick);
    movefile(fullfile(out,'sensitivity_physical.csv'),fullfile(out,"trial_"+replace(pick," ","_")+".csv"));
end
fprintf('TRIAL_DONE\n');
