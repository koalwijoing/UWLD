function audit_frame_exclusions()
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'receiver_source'),'-begin');
rows = cell(2,1);
for d = 1:2
    distance = [5 10];
    distance = distance(d);
    path = strtrim(fileread(fullfile(root,sprintf('案例路径_%dm.txt',distance))));
    runs = uwld_load_results(string(path));
    r = runs{1};
    blocks = cell(numel(r.wave_seeds),1);
    for w = 1:numel(blocks)
        s = uwld_current_replay_data(r,w,"medium");
        keep = {'seed','frame','method','radius_m','included','method_exclusion_reason', ...
            'comparison_exclusion_reason','camera_estimate_valid','aperture_in_window'};
        t = s.rows(:,keep);
        t.distance_m = repmat(distance,height(t),1);
        blocks{w} = t;
    end
    rows{d} = vertcat(blocks{:});
end
writetable(vertcat(rows{:}),fullfile(root,'回放帧排除明细.csv'),'Encoding','UTF-8');
fprintf('FRAME_EXCLUSIONS_PASS\n');
end
