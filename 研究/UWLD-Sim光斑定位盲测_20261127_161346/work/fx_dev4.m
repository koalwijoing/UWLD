w = which('lsb_localize','-all');
fprintf('which -all:\n'); for k=1:numel(w), fprintf('  %s\n', w{k}); end
fprintf('pwd=%s\n', pwd);
fprintf('uwld which=%s\n', which('uwld_localize'));
