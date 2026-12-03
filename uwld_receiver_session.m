function s = uwld_receiver_session(source,seed,dose,options)
% 以相同帧编号联结相机、移动孔径功率与接收机逐比特判决。
% source 为子谐波级数时读取 6F 示例。传入结果结构体时 seed 为种子索引。
arguments
    source = 6
    seed double = []
    dose (1,1) string {mustBeMember(dose,["high","medium","low"])} = "medium"
    options.IncludeProtected (1,1) logical = false
    options.ComputeOOK (1,1) logical = true
end
if isstruct(source)
    if isempty(seed), seed = 1; end
    s = uwld_current_replay_data(source,seed,dose,IncludeProtected=options.IncludeProtected);
    assert(isfinite(s.fps) && s.fps>0 && all(abs(s.frame_duration_s-1/s.fps)<=1e-6/s.fps), ...
        'OOK 回放需要等间隔采样。请检查案例时间轴和帧率。');
    receiver = source.parameters;
else
    if isempty(seed), seed = 638004; end
    validateattributes(seed,{'double'},{'scalar','integer','>=',638000,'<=',638004});
    s = uwld_replay_data(source,seed,dose,IncludeProtected=options.IncludeProtected);
    assert(isequal(s.frame0(:),(0:99)') && max(abs(s.time_s(:)-.04*s.frame0(:)))<1e-10 ...
        && isequal(size(s.power_w),[100,3,2]) && all(abs(s.radii_m(:)-[.00055;.003])<1e-12), ...
        '联合回放的时间轴或双孔径与 5 m 归档约定不符。');
    receiver = struct();
end
assert(any(s.included) || (options.IncludeProtected && any(s.protected.included)), ...
    '当前种子、观测档及孔径下没有有效帧。请检查接收窗是否覆盖移动后的孔径。');
s.ook = [];
if options.IncludeProtected, s.protected.ook = []; end
if options.ComputeOOK
    if any(s.included), s.ook = run_ook(s,s,receiver); end
    if options.IncludeProtected, s.protected.ook = run_ook(s,s.protected,receiver); end
end
end

function o = run_ook(s,stream,receiver)
o = uwld_replay_ook(stream.power_w,s.frame0,s.seed,stream.included,s.fps,s.input_w,receiver);
end
