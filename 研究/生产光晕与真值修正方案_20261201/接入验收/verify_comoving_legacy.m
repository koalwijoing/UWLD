function verify_comoving_legacy(stage)
here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(fileparts(here)));
addpath(root,'-begin');
research = fullfile(root,'研究','5m与10m同条件验证_20261127');
pattern = ["UWLD_20261127_193539*" "UWLD_20261127_193635*"];
evidence = cell(2,1);
for k=1:2
    folder = dir(fullfile(research,pattern(k)));
    runs = uwld_load_results(string(fullfile(folder.folder,folder.name)));
    r = runs{1};
    n = numel(r.x_m);
    % The first eight archived fields suffice for compatibility of the camera,
    % crop coordinates, replay bits and protected-aperture integrals.
    nf = 8;
    r.time_s = r.time_s(1:nf);
    for j=1:numel(r.waves)
        r.waves{j}.ballistic_map_w = r.waves{j}.ballistic_map_w(:,:,1:nf);
        r.waves{j}.metrics = r.waves{j}.metrics(1:nf,:);
    end
    evidence{k} = struct('tracking',uwld_tracking(r,1,"medium",1,[],true), ...
        'view',uwld_view_reference(r,1,3:n-6,7:n-3), ...
        'replay',uwld_current_replay_data(r,1,"medium",[],IncludeProtected=true), ...
        'axis_power',uwld_centered_aperture_power(r,1,r.aperture_radii_m(1)), ...
        'tracker_comparison',uwld_compare_tracking(r,1));
end
old = dir(fullfile(root,'结果','UWLD_20261125_195750*'));
runs = uwld_load_results(string(fullfile(old.folder,old.name)));
s = uwld_receiver_session(runs{1},1,"medium");
expected = [96 3827712 1565384 1555405 1569290];
got = [nnz(s.included) s.ook.total_payload_bits reshape(s.ook.total_errors,1,[])];
assert(isequal(got,expected));
fixture = fullfile(here,'旧口径冻结输出.mat');
if stage=="record"
    assert(~isfile(fixture));
    save(fixture,'evidence','-v7');
else
    old = load(fixture,'evidence');
    assert(isequaln(evidence,old.evidence),'旧归档输出有改动。');
end
fprintf('PASS legacy %s: 5m/10m tracking/crop/replay/protected/axis/plugin; historical 10m %s\n',stage,mat2str(got));
end

