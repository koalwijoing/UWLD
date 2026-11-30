function run_new_wave(seed)
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'frozen'),'-begin');
protocol = jsondecode(fileread(fullfile(root,'协议.json')));
p = jsondecode(fileread(fullfile(root,'frozen','配置_10m.json')));
assert(ismember(seed,protocol.wave_seeds) && protocol.fps==p.fps);
p.wave_seed = seed;
p.frames = protocol.frames;
p.wave_count = 1;
tick = tic;
lastProgress = tic;
w = uwld_wave(p,@report);
assert(max(abs(w.window_power_w/p.input_w-1))<1e-10);
horizontal = (w.power_w+circshift(w.power_w,-1,2))/2;
ballistic_w = (horizontal+circshift(horizontal,-1,1))/2*exp(-(p.absorption+p.scattering)*p.distance_m);
x_m = w.x_m + p.window_m/p.grid/2;
edge_m = [w.x_m,p.window_m/2];
time_s = w.time_s;
meta = struct('seed',seed,'parameters',p,'power_error',max(abs(w.window_power_w/p.input_w-1)), ...
    'spectrum_parameters',w.spectrum_parameters,'runtime_s',toc(tick));
partial = fullfile(root,sprintf('波动_%d.partial.mat',seed));
output = fullfile(root,sprintf('波动_%d.mat',seed));
save(partial,'ballistic_w','x_m','edge_m','time_s','meta','-v7.3');
movefile(partial,output);
fprintf('WAVE_PASS %d %.1f s\n',seed,meta.runtime_s);
    function report(frac,msg)
        if frac==1 || toc(lastProgress)>=15
            fprintf('%d %.0f%% %s\n',seed,100*frac,msg);
            lastProgress = tic;
        end
    end
end
