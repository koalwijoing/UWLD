function scores = uwld_confirmation_scores(evidence,ratio)
% 单帧保留原分数。多帧要求前后半窗在同一个候选像素均有证据。
scores = evidence.peaks;
if ratio==0, return; end
multi = evidence.windows>1;
usable = min(evidence.first_half_z(:,multi),evidence.last_half_z(:,multi)) ...
    >= ratio*scores(:,multi);
block = scores(:,multi);
block(~usable) = NaN;
scores(:,multi) = block;
end
