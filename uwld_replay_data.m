function d = uwld_replay_data(level,seed,dose,sourceFolder,options)
%UWLD_REPLAY_DATA 5 m 归档中相机观测、因果指令和双孔径功率的一条同步序列。
% camera_e 的行、列沿物理 y、x 递增。功率数组按帧、方法、半径索引（W）。
% truth_xy_m 用 288 网格计算物理光心；camera_truth_xy_m 是 144 网格的相机标签。
% frame0 从 0 开始；included 对所有方法和孔径采用相同的有效帧。
arguments
    level (1,1) double {mustBeMember(level,[0 3 6])} = 6
    seed (1,1) double {mustBeInteger,mustBeNonnegative} = 638004
    dose (1,1) string {mustBeMember(dose,["high","medium","low"])} = "medium"
    sourceFolder (1,1) string = "E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j"
    options.IncludeProtected (1,1) logical = false
end
r = uwld_import_python(sourceFolder,level,seed);
assert(r.imported_python.matched_original_hashes && r.parameters.distance_m==5 ...
    && r.parameters.fps==25 && r.parameters.frames==100 && r.parameters.input_w==0.001, ...
    '联合回放需要 5 m、25 fps、100 帧、1 mW 的 6F 正式记录。');
radii = [0.00055 0.003];
assert(all(ismember(radii,r.aperture_radii_m)),'归档未包含所需双孔径。');
d = uwld_current_replay_data(r,1,dose,radii,IncludeProtected=options.IncludeProtected);
end
