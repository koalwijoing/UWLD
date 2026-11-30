function u5_localization()
root=fileparts(mfilename('fullpath'));
path=fullfile(root,'结果','连续光场与统计.mat');
data=load(path,'Amap','Bmap','Cmap','ballistic','ballistic_clean','t_s','wave_seeds','x_m');
x=data.x_m(:).';
[XX,YY]=meshgrid(x);
roi=abs(x)<=.003;
[X,Y]=meshgrid(x(roi)*1e3);
dx=(x(2)-x(1))*1e3;
names=["最大位置","灰度加权","阈值质心","二维椭圆高斯"];
cases=["A","B","C"];
rows=cell(numel(data.t_s)*numel(data.wave_seeds)*3*2*4,12);
i=0;
for k=1:numel(data.wave_seeds)
    for j=1:numel(data.t_s)
        for c=1:3
            if c==1
                image=data.Amap;
                clean=data.ballistic_clean;
            elseif c==2
                image=data.Bmap(:,:,j,k);
                clean=data.ballistic(:,:,j,k);
            else
                image=data.Cmap(:,:,j,k);
                clean=data.ballistic(:,:,j,k);
            end
            truth=[sum(XX.*clean,'all'),sum(YY.*clean,'all')]/sum(clean,'all')*1e3;
            for gain=[1,5]
                input=gain*image(roi,roi);
                for m=1:4
                    tt=tic;
                    estimate=locate(input,X,Y,m);
                    runtime=toc(tt);
                    delta=(estimate-truth)/dx;
                    i=i+1;
                    rows(i,:)={data.wave_seeds(k),data.t_s(j),cases(c),gain,names(m), ...
                        truth(1),truth(2),estimate(1),estimate(2),delta(1),delta(2),runtime};
                end
            end
        end
    end
end
T=cell2table(rows,'VariableNames',{'wave_seed','t_s','configuration','power_mw','method','truth_x_mm','truth_y_mm', ...
    'x_mm','y_mm','dx_px','dy_px','seconds'});
T.error_px=hypot(T.dx_px,T.dy_px);
T.success=T.error_px<=1;
writetable(T,fullfile(root,'结果','传统定位逐帧.csv'),'Encoding','UTF-8');
v1=T(T.power_mw==1,:);
v5=T(T.power_mw==5,:);
assert(max(abs([v1.x_mm-v5.x_mm;v1.y_mm-v5.y_mm]))<.05*dx,'理想线性缩放改变了定位结果。');
fprintf('PASS %d localization evaluations, max scale-induced localization difference %.4g px.\n',height(T), ...
    max(hypot(v1.x_mm-v5.x_mm,v1.y_mm-v5.y_mm))/dx);
end

function c=locate(I,X,Y,method)
% 输入是理想光学像素积分功率。ROI固定，各帧通用。
[peak,k]=max(I(:));
if ~(isfinite(peak) && peak>0)
    c=[NaN,NaN];
    return
end
switch method
    case 1
        c=[X(k),Y(k)];
    case 2
        c=moment(I,X,Y);
    case 3
        c=moment(I.*(I>=.2*peak),X,Y);
    case 4
        % 对峰值 10% 以上的像素拟合 log(G)。拟合常数吸收绝对发射功率。
        keep=I>=.1*peak;
        x=X(keep); y=Y(keep);
        intensity=I(keep)/peak;
        weight=sqrt(intensity);
        design=[ones(size(x)),x,y,x.^2,x.*y,y.^2];
        q=(design.*weight)\(log(intensity).*weight);
        A=[q(4),q(5)/2;q(5)/2,q(6)];
        if ~all(eig(A)<0) || rcond(A)<1e-10
            c=[NaN,NaN];
        else
            c=(-.5*(A\q(2:3))).';
        end
end
end

function a=moment(I,x,y)
a=[sum(x.*I,'all'),sum(y.*I,'all')]/sum(I,'all');
end
