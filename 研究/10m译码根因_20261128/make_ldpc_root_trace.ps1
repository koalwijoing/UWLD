$ErrorActionPreference = 'Stop'
$file = 'E:/UWLD/uwld_replay_ook_ldpc.m'
if ((Get-FileHash -LiteralPath $file).Hash -ne '858C4F87B9A9B85CDF0C4577F82BA4222A3AF9018CAF26530B3AED9DE4615096') {
    throw 'The audited production decoder source changed'
}
$text = Get-Content -LiteralPath $file -Raw
function Replace-Once($original,$anchor,$replacement) {
    $index = $original.IndexOf($anchor,[StringComparison]::Ordinal)
    if ($index -lt 0 -or $original.IndexOf($anchor,$index+$anchor.Length,[StringComparison]::Ordinal) -ge 0) {
        throw "Expected one source anchor: $anchor"
    }
    $original.Remove($index,$anchor.Length).Insert($index,$replacement)
}
$text=Replace-Once $text 'uwld_replay_ook_ldpc(power_w, frame0, seed, included, fps, tx_on_w, ldpc_rate, cal)' 'ldpc_root_trace(power_w, frame0, seed, included, fps, tx_on_w, ldpc_rate, cal, exact)'
$text=Replace-Once $text '        yd = y(c.pilot_bits+1:end);' @'
        if exact(g)~=0
            assert(~physical,'Exact receiver is defined for the equivalent-noise test only.');
            if exact(g)==1 || exact(g)==2
                lo = 0;
                hi = on;
            end
            if exact(g)==1 || exact(g)==3
                sig = sigma0;
            end
        end
        yd = y(c.pilot_bits+1:end);
'@
$text=Replace-Once $text 'cwFail = zeros(1, M*A);' @'
cwFail = zeros(1, M*A);
traceInfo = zeros(nCodewords,M*A);
traceHard = zeros(nCodewords,M*A);
'@
$text=Replace-Once $text '    cwFail(g) = nnz(any(reshape(e, codec.k, nCodewords), 1));' @'
    cwFail(g) = nnz(any(reshape(e, codec.k, nCodewords), 1));
    traceInfo(:,g) = sum(reshape(e,codec.k,nCodewords),1).';
    traceHard(:,g) = sum(reshape((L < 0) ~= coded,codec.n,nCodewords),1).';
'@
$text=Replace-Once $text "    'frame0', frame0, 'included', included, 'config', c, ..." @'
    'trace_info_errors',traceInfo,'trace_hard_errors',traceHard, ...
    'frame0', frame0, 'included', included, 'config', c, ...
'@
Set-Content -LiteralPath (Join-Path $PSScriptRoot 'ldpc_root_trace.m') -Value $text -Encoding utf8
