function weak_fec
here=fileparts(mfilename('fullpath')); addpath(fileparts(fileparts(here)));
files=dir(fullfile(here,'ch_*.mat')); T=table;
for i=1:numel(files)
    d=load(fullfile(here,files(i).name)); a=load(fullfile(here,"radio_"+files(i).name),'cv');
    method=["fixed","previous","velocity","protected"];
    for m=1:4
        eligible=find(d.good(:,m)); [~,index]=min(d.power(eligible,m)); ix=eligible(index); 
        % Weakest covered frame for each controller. Four independent codewords per test.
        for mode=["operating","stress"]
            trans=a.cv.trans; if mode=="stress", trans=trans*a.cv.crossing_scale; end
            x=uwld_replay_modem(d.ball(ix,m)*trans,d.sca(ix,m)*trans,d.frame(ix),d.seed,true,d.p.fps,d.p.input_w,d.p,"OOK","LDPC",d.p.bit_rate,4,ScatterDelay=d.delay);
            S=table(string(files(i).name),method(m),mode,d.frame(ix)+1,d.meta.radius_m*1000,d.p.bit_rate,x.line_rate_bps,x.receiver.noise_bandwidth_hz,...
                x.total_coded_errors,x.coded_count,x.total_bit_errors,x.bit_count,x.total_block_errors,x.block_count, ...
                'VariableNames',{'channel','method','condition','display_frame','radius_mm','net_bps','line_bps','noise_bandwidth_Hz','coded_errors','coded_bits','decoded_errors','info_bits','bad_blocks','blocks'});
            T=[T;S]; %#ok<AGROW>
        end
    end
end
writetable(T,fullfile(here,'弱帧LDPC译码.csv'));
end
