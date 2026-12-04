function evaluate(specs,suffix)
here=fileparts(mfilename('fullpath')); root=fileparts(fileparts(here)); addpath(root);
if nargin<1, specs=["screen","100m","101m","wide","101low"]; end
if nargin<2, suffix=""; end
models=["fixed","previous","velocity","protected"];
T=table; M=table;
for name=specs
    files=dir(fullfile(here,"ch_"+name+"_*.mat")); assert(~isempty(files));
    peak=0;
    for i=1:numel(files)
        d=load(fullfile(here,files(i).name)); peak=max(peak,max(d.power(d.good)));
    end
    response=d.p.responsivity_a_w*d.p.coupling;
    % Reference 50-ohm front end, conversion 5000 V/A, limit 5 V. Reserve 20%.
    loss=max(0,ceil(10*log10(peak*response*5000/4)));
    trans=10^(-loss/10);
    for i=1:numel(files)
        d=load(fullfile(here,files(i).name)); p=d.p; [F,n]=size(d.good);
        rx=d.power*trans; err=nan(F,n); ber=err;
        [masks,~,groups]=unique(d.good.','rows');
        for j=1:size(masks,1)
            cols=find(groups==j); valid=masks(j,:).';
            if ~any(valid),continue;end
            o=uwld_replay_ook(rx(:,cols),d.frame,d.seed,valid,p.fps,p.input_w,p,[],true);
            assert(all(o.total_errors==sum(o.errors(valid,:),1).','all'));
            err(:,cols)=o.errors; ber(:,cols)=o.ber;
        end
        nbits=floor(p.bit_rate/p.fps)-p.pilot_bits;
        c=uwld_receiver_settings(p); target=0.003;
        threshold=fzero(@(w) midpoint(c,w)-target,[0,1]);
        cps=c; cps.thermal_density_a_sqrt_hz=0.44*29.2e-12;
        deviceThresh=fzero(@(w) midpoint(cps,w)-target,[0,1]);
        sensitivity=threshold/min(rx(d.good(:,1),1));
        cir=uwld_replay_modem(d.ball*trans,d.sca*trans,d.frame,d.seed,d.good,p.fps,p.input_w,p,"OOK","None",p.bit_rate,4,ScatterDelay=d.delay);
        % Secondary check around the BER boundary. Post-collection loss is common to all methods.
        dim=uwld_replay_modem(d.ball*trans*sensitivity,d.sca*trans*sensitivity,d.frame,d.seed,d.good,p.fps,p.input_w,p,"OOK","None",p.bit_rate,16,ScatterDelay=d.delay);
        cv=struct('loss_db',loss,'trans',trans,'crossing_scale',sensitivity,'delay_rms_s',cir.scatter_delay.rms_delay_s,'rate_Hz',p.bit_rate);
        save(fullfile(here,"radio_"+files(i).name),'cv','cir','dim','err','ber','nbits');
        validMain=d.good(:,1)&d.good(:,4); subset=find(validMain);
        [~,oi]=sort(d.power(subset,1)); low=false(F,1); low(subset(oi(1:ceil(.10*numel(subset)))))=true;
        for m=1:n
            use=d.good(:,m); pair=validMain & use; weak=low & use;
            X=table(repmat(name,F,1),repmat(1000*d.meta.radius_m,F,1),repmat(models(m),F,1),d.frame+1,d.frame/p.fps,use,pair,weak, ...
                d.power(:,m),rx(:,m),err(:,m),ber(:,m),repmat(nbits,F,1).*use,dim.bit_errors(:,m), ...
                'VariableNames',{'case_id','radius_mm','method','display_frame','time_s','covered_ready','primary_available','weak_available','aperture_W','after_atten_W','errors','ber','tested_bits','sensitivity_cir_errors'});
            T=[T;X]; %#ok<AGROW>
            S=table(name,d.meta.radius_m*1000,models(m),nnz(use),nnz(pair),nnz(weak),sum(err(use,m)),nbits*nnz(use),nnz(ber(use,m)>target), ...
              mean(d.power(pair,m)),min(d.power(pair,m)),mean(d.power(weak,m)),loss,max(d.power(use,m))*response*5000,nnz(d.power(use,m)*response*5000>5), ...
              min(rx(pair,m)),threshold,deviceThresh,10*log10(min(rx(pair,m))/threshold),cir.total_bit_errors(m),cir.bit_count(m), ...
              dim.total_bit_errors(m),dim.bit_count(m),-10*log10(sensitivity),d.meta.edge_max,d.meta.scatter_l2,cir.scatter_delay.rms_delay_s, ...
              'VariableNames',{'case_id','radius_mm','method','frames','pair_available','weak_available','errors','bits','frames_above_target','mean_W','min_W','weak_mean_W','atten_dB','raw_peak_V','frames_above_5V','min_after_W','target_W','PDA_spec_target_W','margin_dB','cir_errors','cir_bits','stress_errors','stress_bits','extra_stress_loss_dB','edge_max','halo_l2','scatter_delay_rms_s'});
            M=[M;S]; %#ok<AGROW>
        end
        writetable(T,fullfile(here,"回放逐帧"+suffix+".csv")); writetable(M,fullfile(here,"全工况汇总"+suffix+".csv"));
        fprintf('FINISHED %s R%.0f at %.0f dB, %d bits per valid frame\n',name,1000*d.meta.radius_m,loss,nbits);
    end
end
end
function b=midpoint(c,p)
[i,s0,s1]=uwld_receiver_noise(c,p);
b=(erfc(i/(2*sqrt(2)*s0))+erfc(i/(2*sqrt(2)*s1)))/4;
end


