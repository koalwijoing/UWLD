$ErrorActionPreference = 'Stop'
$dir = $PSScriptRoot
$protocol = Get-Content -LiteralPath (Join-Path $dir '配对协议.json') -Raw | ConvertFrom-Json
$raw = Import-Csv -LiteralPath (Join-Path $dir '配对原始结果.csv')
$stats = Import-Csv -LiteralPath (Join-Path $dir '四档配对汇总.csv')
$masks = Import-Csv -LiteralPath (Join-Path $dir '有效与排除帧.csv')
$pairs = @($raw | Group-Object wave_seed,receive_seed,noise_uA)
$counts = @('ook_errors','ook_bits','pre_ldpc_errors','coded_bits','info_errors','info_bits','failed_words','words')
if ($pairs.Count -ne 36 -or $stats.Count -ne 8 -or $masks.Count -ne 3) { throw 'Data completeness check failed' }
foreach ($pair in $pairs) {
    $items=$pair.Group
    if ($items.Count -ne 2 -or ($items.branch | Sort-Object -Unique).Count -ne 2) { throw 'Pairing key is not unique' }
    foreach ($name in @('ook_bits','coded_bits','info_bits','words','valid_frames')) {
        if ($items[0].$name -ne $items[1].$name) { throw "Denominator mismatch: $name" }
    }
    if ([math]::Abs([double]$items[0].mean_power_uW - [double]$items[1].mean_power_uW) -gt 1e-12) {
        throw 'Mean powers differ in pair'
    }
}
foreach ($row in $stats) {
    $selection=@($raw | Where-Object { $_.noise_uA -eq $row.noise_uA -and $_.branch -eq $row.branch })
    if ($selection.Count -ne 9) { throw 'Incorrect per-arm sample size' }
    foreach ($name in $counts) {
        if (($selection | Measure-Object -Property $name -Sum).Sum -ne [long]$row.$name) {
            throw "Count mismatch: $name"
        }
    }
}
foreach ($row in $masks) {
    if ([int]$row.valid + [int]$row.warmup + [int]$row.selected_aperture_outside + [int]$row.other_method -ne [int]$row.frames) { 
        throw 'Invalid frame mask counts'
    }
}
'PASS 36 matched pairs, 8 pooled rows, exact count totals and equal mean powers'

