function m = ds_medium(p,phase,steps)
% 场在核心区域满足去除活塞项后的相位投影。
if isempty(phase)
    m=[];
    return
end
assert(isequal(size(phase),[p.grid,p.grid,p.layers]) && all(isfinite(phase),'all'), ...
    '需要单帧有限、完整的相位屏。');
dz=p.distance_m/p.layers;
projected=(phase-mean(phase,[1,2])).*(p.wavelength_m/(2*pi));
m=struct('half',p.window_m/2,'core',p.window_m/3,'dx',p.window_m/p.grid, ...
    'n0',p.water_index,'dz',dz,'L',p.distance_m,'n',p.grid, ...
    'projected',projected,'hmax',dz/steps);
end
