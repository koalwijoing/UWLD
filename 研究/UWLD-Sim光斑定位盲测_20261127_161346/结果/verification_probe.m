function verification_probe()
root = 'E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346';
p = fullfile(root,'结果','freeze_fingerprint.json');
try
    md = java.security.MessageDigest.getInstance('SHA-256');
    fid = fopen(p,'r'); b = fread(fid,Inf,'*uint8'); fclose(fid);
    d = md.digest(b); h = upper(reshape(dec2hex(typecast(d,'uint8'),2)',1,[]));
    disp(['java sha ok: ' h]);
catch e
    disp(['java err: ' e.message]);
end
try
    netObj = System.Security.Cryptography.SHA256.Create();
    fid = fopen(p,'r'); b = fread(fid,Inf,'*uint8'); fclose(fid);
    d = netObj.ComputeHash(b); h2 = upper(reshape(dec2hex(uint8(d),2)',1,[]));
    disp(['dotnet sha ok: ' h2]);
catch e
    disp(['dotnet err: ' e.message]);
end
% readtable probes
P = fullfile(root,'test_predictions.csv');
T = readtable(P,'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- predictions ---');
disp(size(T));
disp(string(T.Properties.VariableNames));
disp(T.Properties.VariableTypes);
disp(class(T.valid));
disp(class(T.failure_reason));
disp(['valid sum=' num2str(nnz(T.valid))]);
disp(['n unique obs=' num2str(numel(unique(T.observation_id)))]);
disp(['n unique frame=' num2str(numel(unique(T.frame_id)))]);
S = readtable(fullfile(root,'test_scores.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- scores ---');
disp(size(S));
disp(S.Properties.VariableTypes);
disp(['valid=0 count=' num2str(nnz(~S.valid))]);
disp(['failure_reason sample valid row: [' char(S.failure_reason(1)) ']']);
disp(['failure_reason unique: ' strjoin(unique(string(S.failure_reason)),'|')]);
% summary
U = readtable(fullfile(root,'test_summary.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- summary ---');
disp(size(U));
disp(string(U.Properties.VariableNames));
disp(['group_label unique: ' strjoin(unique(string(U.group_label)),'|')]);
% paired
V = readtable(fullfile(root,'paired_comparison.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- paired ---');
disp(size(V));
disp(string(V.Properties.VariableNames));
% selection
W = readtable(fullfile(root,'validation_selection.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- selection ---');
disp(size(W));
disp(['configs: ' strjoin(string(W.config_id),'|')]);
% validation scores
VS = readtable(fullfile(root,'结果','validation_scores.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- validation_scores ---');
disp(size(VS));
disp(['configs: ' strjoin(unique(string(VS.config_id)),'|')]);
disp(['n valid=0: ' num2str(nnz(~VS.valid))]);
disp(['reasons: ' strjoin(unique(string(VS.failure_reason(~VS.valid))),'|')]);
% labels
L = readtable(fullfile('E:/UWLD/数据集/UWLD-Sim-v0.1','labels.csv'),'TextType','string','Encoding','UTF-8','Delimiter',',');
disp('--- labels ---');
disp(size(L));
disp(['test rows: ' num2str(nnz(string(L.split)=="test"))]);
disp(['unique test frame: ' num2str(numel(unique(string(L.frame_id(string(L.split)=="test")))))]);
% json
f = jsondecode(fileread(fullfile(root,'结果','test_predictions_fingerprint.json')));
disp(['fp written_at class: ' class(f.written_at) ' value: ' char(string(f.written_at))]);
f2 = jsondecode(fileread(fullfile(root,'结果','score_fingerprint.json')));
disp(['scored_at: ' char(string(f2.scored_at))]);
% datetime parse test
try
    t = datetime(string(f.written_at),'InputFormat','yyyy-MM-dd HH:mm:ss');
    disp(['parsed: ' char(t)]);
catch e
    disp(['datetime err: ' e.message]);
end
disp('PROBE_DONE');
end