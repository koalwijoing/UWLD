function run_distance_optics(distance)
% Both distances share the optical parameters and paired wave seeds.
root = fileparts(mfilename('fullpath'));
addpath('E:/UWLD','-end');
addpath(fullfile(root,'frozen'),'-begin');
p = uwld_defaults();
p.distance_m = distance;
p.waist_m = 0.9e-3;
p.grid = 288;
p.frames = 100;
p.wave_seed = 645810;
p.wave_count = 3;
p.subharmonic_levels = 6;
p.mc_seed = 804100 + 100*distance;
p.mc_count = 24;
p.packets = 76288;
p.stratified = true;
p.layer_proposal = [0.84 0.05 0.10 0.01];
p.decision_noise_rms_a = 0.4e-6;
p.responsivity_a_w = 0.30;
p.coupling = 0.80;
fid = fopen(fullfile(root,sprintf('配置_%dm.json',distance)),'w','n','UTF-8');
assert(fid>=0);
fprintf(fid,'%s',jsonencode(p,'PrettyPrint',true));
fclose(fid);
previousTime = tic;
fprintf('Begin %g m, %s\n',distance,version);
r = run_matched_optics(p,@report);
assert(max(abs([r.scattering.ledger.relative_closure_error])) < 1e-12);
assert(max(cellfun(@(s) s.max_unattenuated_power_error_rel,r.series)) < 1e-10);
assert(isequal(r.scattering.centers_m,r.x_m) || max(abs(r.scattering.centers_m-r.x_m))<1e-15);
out = uwld_export(r,root);
fprintf('OPTICS_DONE %g m %s\n',distance,out);
fid = fopen(fullfile(root,sprintf('案例路径_%dm.txt',distance)),'w','n','UTF-8');
assert(fid>=0);
fprintf(fid,'%s\n',out);
fclose(fid);
    function report(f,m)
        if toc(previousTime)>=12 || f==1
            fprintf('%g m %.1f%% %s\n',distance,100*f,m);
            previousTime = tic;
        end
    end
end
