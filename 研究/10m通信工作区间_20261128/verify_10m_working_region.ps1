$ErrorActionPreference = 'Stop'
$d = $PSScriptRoot
$q = Get-Content -LiteralPath (Join-Path $d '验证协议.json') -Raw | ConvertFrom-Json
$summary = Import-Csv -LiteralPath (Join-Path $d '10m工作区间汇总.csv')
$runs = Import-Csv -LiteralPath (Join-Path $d '逐种子回放.csv')
$frames = Import-Csv -LiteralPath (Join-Path $d '逐帧功率与排除.csv')
$details = Import-Csv -LiteralPath (Join-Path $d '逐帧误码.csv')
$expectedPerNoise = $q.wave_seeds.Count * $q.receive_seeds.Count
if ($summary.Count -ne $q.noise_rms_uA.Count -or $runs.Count -ne $summary.Count * $expectedPerNoise) {
    throw 'Replay matrix size mismatch'
}
$maskedFrames = @{}
foreach ($wave in $q.wave_seeds) {
    $waveFrames = @($frames | Where-Object { [int]$_.wave_seed -eq $wave })
    $valid = @($waveFrames | Where-Object included -eq '1')
    if ($waveFrames.Count -ne $q.archive_constraints.frames -or
        @($valid | Where-Object { [int]$_.frame0 -lt 2 -or $_.selected_valid -ne '1' }).Count -gt 0) {
        throw "Invalid frame mask for wave $wave"
    }
    $maskedFrames[$wave] = $valid.Count
}
foreach ($entry in $summary) {
    $sample = @($runs | Where-Object noise_uA -eq $entry.noise_uA)
    $frameSample = @($details | Where-Object noise_uA -eq $entry.noise_uA)
    if ($sample.Count -ne $expectedPerNoise -or
        $frameSample.Count -ne ($maskedFrames.Values | Measure-Object -Sum).Sum * $q.receive_seeds.Count) {
        throw "Wrong run or frame observations at $($entry.noise_uA)"
    }
    foreach ($name in @('ook_errors','ook_bits','pre_ldpc_errors','coded_bits','info_errors','info_bits','failed_words','words')) {
        $count = ($sample | Measure-Object -Property $name -Sum).Sum
        if ($count -ne [long]$entry.$name) { throw "Inconsistent sum for $name at $($entry.noise_uA)" }
    }
    if (($frameSample | Measure-Object -Property ook_errors -Sum).Sum -ne [long]$entry.ook_errors) {
        throw "Frame-level OOK errors mismatch at $($entry.noise_uA)"
    }
}
"PASS independent CSV audit: $($runs.Count) runs, $($summary.Count) conditions, $($frames.Count) original optical frames"

