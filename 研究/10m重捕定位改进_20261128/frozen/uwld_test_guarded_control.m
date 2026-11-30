function [cmd,state,limited,score,estimate] = uwld_test_guarded_control(camera,axis,time,edges,r,tracker)
if nargin<6, tracker = @uwld_guarded_tracker; end
g = tracker(camera,axis,time);
n = numel(time);
cmd = zeros(n,2);
state = repmat("initial",n,1);
limited = false(n,1);
bound = [edges(1)+r,edges(end)-r];
for k = 2:n
    state(k) = g.status(k-1);
    desired = g.commands_m(k,:);
    if state(k)=="hold"
        desired = cmd(k-1,:);
    elseif state(k)=="search" || ~all(isfinite(g.estimates_m(k-1,:)))
        desired = [0 0];
    end
    bounded = min(max(desired,bound(1)),bound(2));
    step = bounded-cmd(k-1,:);
    limit = g.config.max_speed_m_s*(time(k)-time(k-1));
    if norm(step)>limit
        step = step*(limit/norm(step));
        limited(k) = true;
    end
    limited(k) = limited(k) || any(desired~=bounded);
    cmd(k,:) = cmd(k-1,:)+step;
end
score = g.confidence_z;
estimate = g.measurements_m;
end
