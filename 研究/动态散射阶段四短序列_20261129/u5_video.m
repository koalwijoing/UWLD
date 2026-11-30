function u5_video(mat_path,output_dir)
% 物理帧时刻保留在视频顶栏。5 fps 为慢放，固定色标覆盖 1 和 5 mW。
root=fileparts(mfilename('fullpath'));
if nargin<1, mat_path=fullfile(root,'结果','连续光场与统计.mat'); end
if nargin<2, output_dir=fullfile(root,'结果'); end
d=load(mat_path,'Amap','Bmap','Cmap','scatter','t_s','wave_seeds','x_m');
roi=find(abs(d.x_m)<=.003);
dx=d.x_m(2)-d.x_m(1);
limits=[1e-4,400];
palette=turbo(256);
W=1360;
H=500;
for power=[1,5]
    select=1:numel(d.wave_seeds);
    if power==5, select=1; end
    for k=select
        output=fullfile(output_dir,sprintf('ABC_%d_%dmW_5fps慢放.mp4',d.wave_seeds(k),power));
        writer=VideoWriter(output,'MPEG-4');
        writer.FrameRate=5;
        writer.Quality=93;
        open(writer);
        closeWriter=onCleanup(@()close(writer));
        for j=1:numel(d.t_s)
            panels={d.Amap(roi,roi),d.Bmap(roi,roi,j,k),d.Cmap(roi,roi,j,k),d.scatter(:,:,j,k)};
            labels={'A  无湍流＋静态散射','B  动态湍流＋静态散射','C  动态湍流＋动态散射','C  直接估计的散射光晕'};
            frame=repmat(reshape(uint8([16,23,34]),1,1,3),H,W,1);
            header=sprintf('5 m 动态联合光场   |   %d mW   |   种子 %d   |   %d / %d 帧   |   物理时间 %.2f s', ...
                power,d.wave_seeds(k),j,numel(d.t_s),d.t_s(j));
            frame=caption(frame,[28,12],header,27);
            for panel=1:4
                col=24+(panel-1)*333;
                frame=caption(frame,[col,65],labels{panel},19);
                cimg=render_panel(panels{panel}*power/dx^2,palette,limits,304);
                frame(104:407,col:col+303,:)=cimg;
                if panel==4, extent='横向范围 ±12 mm'; else, extent='中心视窗 ±3 mm'; end
                frame=caption(frame,[col,411],extent,16);
            end
            colorbar=uint8(round(255*reshape(palette,[1,256,3])));
            colorbar=imresize(colorbar,[13,450],'nearest');
            frame(472:484,38:487,:)=colorbar;
            frame=caption(frame,[512,456],'固定对数色标 10^{-4}–400 W/m²   |   25 fps 仿真采样 · 5 fps 慢放',17);
            writeVideo(writer,frame);
            if j==1 && k==1 && power==1
                imwrite(frame,fullfile(output_dir,'视频首帧预览.png'));
            end
        end
        clear closeWriter
        v=VideoReader(output);
        count=0;
        while hasFrame(v), readFrame(v); count=count+1; end
        assert(count==numel(d.t_s),'视频帧数校验失败。');
        fprintf('PASS %d decoded frames for seed %d, %d mW.\n',count,d.wave_seeds(k),power);
    end
end
end

function p=render_panel(a,c,lim,N)
v=(log10(max(a,lim(1)))-log10(lim(1)))/diff(log10(lim));
idx=1+floor(255*min(1,max(0,v)));
rgb=uint8(round(ind2rgb(flipud(idx),c)*255));
p=imresize(rgb,[N,N],'nearest');
end

function f=caption(f,x,t,s)
f=insertText(f,x,t,'Font','Microsoft YaHei','FontSize',s,'TextColor','white','BoxOpacity',0);
end
