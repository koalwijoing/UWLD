function verify_mbps()
% 100 Mb/s replay fix: bitwise checks.
%   base  = HEAD copies (before the fix)
%   prod  = E:/UWLD (old range must take the untouched whole-frame code)
%   t100 / t50000 / t1M = new files forced onto the chunked/streaming path with chunk 100 / 50000 / 2^20
root = 'C:\Users\qq226\AppData\Local\Temp\aud\mbps';
prod = 'E:\UWLD';
addpath(prod);
dirs = struct('base',fullfile(root,'base'),'prod',prod,'t100',fullfile(root,'t100'), ...
    't50000',fullfile(root,'t50000'),'t1M',fullfile(root,'t1M'));
sigma = 2e-6;                                  % default decision noise RMS (A)
onW = @(x) 2*sigma*x/0.24;                     % power giving on/(2*sigma) = x with R*coupling = 0.24
gen = RandStream('mrg32k3a','Seed',20261202);
phys = struct('noise_model','physical','noise_bandwidth_hz',2.5e6,'thermal_density_a_sqrt_hz',1e-10, ...
    'background_power_w',2e-7,'dark_current_a',1e-9,'apd_gain',10,'apd_excess_factor',3);

% ---- uncoded cases: {name, P, frame0, included, fps, receiver, versions}
U = {};
P = onW(1.2+1.5*rand(gen,151,3,2)); P(7,2,1) = 0; P(9,:,2) = onW(40);
U(end+1,:) = {'U1 legacy 1 Mb/s, frames 0-150 (mt19937 then mrg32k3a), 3x2', P,(0:150).',[],25,struct(), ...
    {'prod','t100','t50000','t1M'}};
P = 1e-7*(0.8+1.2*rand(gen,21,2,2)); inc = rand(gen,21,1)>0.3; inc(1) = false;
r = phys; r.bit_rate = 5e6;
U(end+1,:) = {'U2 5 Mb/s physical APD noise, subset of frames, 2x2', P,(0:20).',inc,25,r, ...
    {'prod','t100','t50000','t1M'}};
P = onW(1.5+2*rand(gen,7,1,2));
U(end+1,:) = {'U3 50 Mb/s (2e6 bits/frame, largest old-path frame), 1x2', P,(0:6).',[],25,struct('bit_rate',5e7), ...
    {'prod','t50000','t1M'}};
r = phys; r.bit_rate = 1e7; r.samples_per_bit = 8; r.pilot_bits = 256;
P = 1e-7*(0.8+1.2*rand(gen,11,3,1));
U(end+1,:) = {'U4 10 Mb/s at 30 fps, 8 samples/bit, 256 pilots, physical, 3x1', P,(0:10).',[],30,r, ...
    {'prod','t100','t50000','t1M'}};
P = onW(1+rand(gen,5,2,1));
U(end+1,:) = {'U5 2 Mb/s, 1000 pilots (first chunk longer than chunk 100), 2x1', P,(0:4).',[],25, ...
    struct('bit_rate',2e6,'pilot_bits',1000),{'prod','t100','t50000','t1M'}};
allSame = true;
for q = 1:size(U,1)
    [name,P,frame0,inc,fps,rec,vers] = U{q,:};
    ref = run_version(dirs.base,'uwld_replay_ook',P,frame0,638001,inc,fps,1e-3,rec);
    line = sprintf('%s: errors %d, base bits %d |',name,sum(ref.total_errors(:)),ref.total_payload_bits);
    for v = vers
        o = run_version(dirs.(v{1}),'uwld_replay_ook',P,frame0,638001,inc,fps,1e-3,rec);
        same = isequaln(ref,o);
        allSame = allSame && same;
        line = [line sprintf(' %s identical %d',v{1},same)]; %#ok<AGROW>
    end
    fprintf('UNCODED %s\n',line);
end

% ---- LDPC cases: {name, P, frame0, included, fps, cal, versions}
Lc = {};
P = onW(1.0+0.25*rand(gen,6,1,1));
Lc(end+1,:) = {'L1 1 Mb/s, 5 frames, 3 codewords + padding, 1x1', P,(0:5).',[],25,struct(), ...
    {'prod','t100','t50000','t1M'}};
P = 1.3e-7*(1+0.25*rand(gen,9,2,2)); inc = true(9,1); inc([1 4]) = false;
r = phys; r.bit_rate = 5e6;
Lc(end+1,:) = {'L2 5 Mb/s physical APD noise, frames 0-8 minus 3, 2x2', P,(0:8).',inc,25,r, ...
    {'prod','t50000','t1M'}};
P = onW(1.05+0.2*rand(gen,5,1,1));
Lc(end+1,:) = {'L3 2 Mb/s, 1000 pilots (first chunk is pilot only at chunk 100), 1x1', P,(0:4).',[],25, ...
    struct('bit_rate',2e6,'pilot_bits',1000),{'prod','t100','t50000','t1M'}};
P = onW(1.1+0.2*rand(gen,4,1,1));
Lc(end+1,:) = {'L4 1 Mb/s at 15 fps (66,666 bits/frame), 3 frames, 1x1', P,(0:3).',[],15,struct(), ...
    {'prod','t100','t50000','t1M'}};
for q = 1:size(Lc,1)
    [name,P,frame0,inc,fps,cal,vers] = Lc{q,:};
    ref = run_version(dirs.base,'uwld_replay_ook_ldpc',P,frame0,638001,inc,fps,1e-3,'1/2',cal);
    line = sprintf('%s: codewords %d, raw %d, coded %d, info %d, failed cw %d |',name, ...
        ref.config.codewords,sum(ref.raw_errors_per_frame(:)),sum(ref.total_errors_uncoded(:)), ...
        sum(ref.total_errors_ldpc(:)),sum(ref.codeword_failures(:)));
    for v = vers
        o = run_version(dirs.(v{1}),'uwld_replay_ook_ldpc',P,frame0,638001,inc,fps,1e-3,'1/2',cal);
        same = isequaln(ref,o);
        allSame = allSame && same;
        line = [line sprintf(' %s identical %d',v{1},same)]; %#ok<AGROW>
    end
    fprintf('LDPC %s\n',line);
end
fprintf('VERIFY all comparisons identical %d\n',allSame);
end

function o = run_version(folder,fname,varargin)
isProd = strcmpi(folder,'E:\UWLD');
if ~isProd, addpath(folder,'-begin'); end
clear('uwld_replay_ook','uwld_replay_ook_ldpc');
assert(strcmpi(fileparts(which(fname)),folder),'wrong version on path for %s',folder);
cleaner = onCleanup(@() restore(folder,isProd));
o = feval(fname,varargin{:});
end

function restore(folder,isProd)
if ~isProd, rmpath(folder); end
clear('uwld_replay_ook','uwld_replay_ook_ldpc');
end
