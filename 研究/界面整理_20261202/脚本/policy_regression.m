function policy_regression()
% 随动光晕只应改变新运行的 5 m 物理仿真。在 HEAD（T0）与提交 1（T1）上运行同一组非 5 m 算例，
% 去掉新增的两个参数字段 halo_motion、truth_reference 以及耗时和源码指纹后比较整个输出。
root = 'C:\Users\qq226\AppData\Local\Temp\aud\commit2';
cases = struct('name',{},'changes',{});
cases(end+1) = struct('name','10 m，湍流，96²，4 帧，散射', ...
    'changes',struct('distance_m',10,'turbulence',true,'frames',4,'grid',96,'layers',20, ...
    'packets',4096,'directions',8));
cases(end+1) = struct('name','100 m 深海静态，288²，散射', ...
    'changes',struct('wavelength_m',450e-9,'waist_m',0.05,'window_m',0.2,'grid',288, ...
    'absorption',0.04,'scattering',0.01,'main_radius_m',0.05,'comparison_radius_m',0.025, ...
    'fov_deg',10,'turbulence',false,'frames',1,'packets',8192,'distance_m',100));
cases(end+1) = struct('name','5 m 解析预览', ...
    'changes',struct('mode','preview'));
ok = true;
for q = 1:numel(cases)
    a = run_in(fullfile(root,'T0'),cases(q).changes);
    b = run_in(fullfile(root,'T1'),cases(q).changes);
    newFields = isfield(b.parameters,'halo_motion') && isfield(b.parameters,'truth_reference');
    policy = sprintf('%s/%s',b.parameters.halo_motion,b.parameters.truth_reference);
    b.parameters = rmfield(b.parameters,{'halo_motion','truth_reference'});
    same = isequaln(rmfield(a,{'execution','source_version'}),rmfield(b,{'execution','source_version'}));
    ok = ok && same && newFields && strcmp(policy,'fixed/joint');
    fprintf('POLICY %s: T1 policy %s, outputs identical to HEAD apart from the two new fields %d\n', ...
        cases(q).name,policy,same);
end
fprintf('POLICY all pass %d\n',ok);
end

function r = run_in(tree,changes)
restoredefaultpath;
addpath(tree,'-begin');
clear functions %#ok<CLFUNC>
assert(strcmpi(fileparts(which('uwld_run')),tree));
p = uwld_defaults();
for key = string(fieldnames(changes)).'
    p.(key) = changes.(key);
end
r = uwld_run(p,[],0,true);
end
