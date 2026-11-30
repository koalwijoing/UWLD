function u5_check_proposal()
root=fileparts(mfilename('fullpath'));
ref=fullfile(fileparts(root),'动态散射估计器与应用验收_20261129');
addpath(root,ref);
p=u4_setup(ref);
p.frames=20; p.fps=25; p.wave_seed=638001;
u5_wave_stream(p,[],@check,20);
    function check(~,~,~,phase)
        m=ds_medium(p,phase,16);
        m.grid_half=m.half; m.profile=1; m.use_mex=true;
        sphere=uwld_scatter_phase(p);
        inv=griddedInterpolant(sphere.unique_cdf,sphere.cdf_mu,'linear','nearest');
        radii=[p.main_radius_m,p.comparison_radius_m];
        N=4096;
        K=8;
        rng=RandStream('mrg32k3a','Seed',656601);
        rows=table();
        cases=[0,0,.008,.002,-.003; .0029,0,.012,-.025,.01; .005,0,.045,-.07,.01];
        for i=1:size(cases,1)
            x=cases(i,:);
            pos=repmat([x(1:2),p.distance_m-x(3)],N,1);
            dir=[x(4:5),1]; dir=dir/norm(dir);
            angles=repmat(dir,N,1);
            left=draw_analog(pos,angles);
            right=u3_conditional(p,m,sphere,inv,pos,angles,ones(N,1),rand(rng,N,K,3),radii,zeros(N,1),[.008,.012,.024,.048],"region",false);
            legacy=u3_conditional(p,m,sphere,inv,pos,angles,ones(N,1),rand(rng,N,K,3),radii,zeros(N,1),[.008,.012,.024,.048],"legacy",false);
            for k=1:3
                se=hypot(std(right(:,k)),std(left(:,k)))/sqrt(N);
                z=(mean(right(:,k))-mean(left(:,k)))/se;
                data=table(i,k,mean(left(:,k)),mean(right(:,k)),mean(legacy(:,k)),se,z, ...
                    'VariableNames',{'site','region','physical_angle_reference','region_IS','legacy_IS','independent_SE','z'});
                rows=[rows;data]; %#ok<AGROW>
            end
        end
        writetable(rows,fullfile(root,'关键帧','曲线定点角度提议复核.csv'),'Encoding','UTF-8');
        fprintf('Fixed collision curved tests: max finite difference %.3f SE.\n',max(abs(rows.z),[],'omitnan'));
        function score=draw_analog(pos,angles)
            ids=repmat((1:N).',K,1);
            dirs=ds_rotate(angles(ids,:),inv(rand(rng,N*K,1)),2*pi*rand(rng,N*K,1));
            [land,last,len,status,~]=u3_advance(pos(ids,:),dirs,Inf(size(ids)),p.distance_m,m);
            accepts=status==1 & last(:,3)>=cosd(p.fov_deg);
            windows=max(abs(land(:,1:2)),[],2)<p.window_m/2;
            radius=sqrt(sum(land(:,1:2).^2,2));
            w=exp(-(p.absorption+p.scattering)*len).*accepts/K;
            masks=[windows,radius<=radii];
            score=zeros(N,3);
            for j=1:3
                score(:,j)=accumarray(ids,w.*masks(:,j),[N 1]);
            end
        end
    end
end
