function u7_validate_wave()
root=fileparts(mfilename('fullpath'));
research=fileparts(root);
old=fullfile(research,'动态散射阶段四短序列_20261129');
dep=fullfile(research,'动态散射估计器与应用验收_20261129');
addpath(root,old,dep);
p=u4_setup(dep);
p.grid=96; p.layers=160; p.frames=5; p.wave_seed=638002;
original=cell(2,1);
u5_wave_stream(p,[],@collect,[2,5]);
u7_wave_selected(p,[],@compare,[2,5]);
fprintf('PASS selected wave frames have bitwise identical ballistic maps, phases and timing.\n');
    function collect(frame,t,b,phase)
        idx=find([2,5]==frame);
        original{idx}={t,b,phase};
    end
    function compare(frame,t,b,phase)
        idx=find([2,5]==frame);
        input=original{idx};
        assert(isequal(input{1},t) && isequal(input{2},b) && isequal(input{3},phase));
    end
end
