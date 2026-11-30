$ErrorActionPreference='Stop'
$d=$PSScriptRoot
$before=Import-Csv -LiteralPath 'E:/UWLD/研究/10m通信工作区间_20261128/逐种子回放.csv'
$rows=@(Get-ChildItem -LiteralPath $d -Filter '配对验收_*.csv' | ForEach-Object { Import-Csv -LiteralPath $_.FullName })
if ($rows.Count -ne 27) { throw 'Missing paired runs' }
$seen=@{}
foreach($r in $rows){
    $key="$($r.wave_seed)/$($r.receive_seed)/$($r.noise_uA)"
    if($seen.ContainsKey($key)){throw 'Duplicate run'}
    $seen[$key]=$true
    $old=@($before | Where-Object { $_.wave_seed -eq $r.wave_seed -and $_.receive_seed -eq $r.receive_seed -and $_.noise_uA -eq $r.noise_uA })
    if ($old.Count -ne 1 -or $old[0].failed_words -ne $r.baseline_failed -or
        $old[0].info_errors -ne $r.baseline_errors -or $old[0].words -ne $r.words -or
        $old[0].info_bits -ne $r.info_bits -or $old[0].valid_frames -ne $r.paired_frames -or
        $r.protected_frames -ne '98' -or [double]$r.min_protected_uW -lt 1) { throw "Mismatched baseline or mask $key" }
}
$result=$rows | Group-Object noise_uA | ForEach-Object {
    $g=$_.Group
    $bits=($g | Measure-Object info_bits -Sum).Sum
    [pscustomobject]@{
        noise_uA=[double]$_.Name
        baseline_failed=($g | Measure-Object baseline_failed -Sum).Sum
        protected_failed=($g | Measure-Object protected_failed -Sum).Sum
        words=($g | Measure-Object words -Sum).Sum
        protected_ber=($g | Measure-Object protected_errors -Sum).Sum/$bits
        info_bits=$bits
    }
} | Sort-Object noise_uA
$result | Export-Csv -LiteralPath "$d/验收汇总.csv" -Encoding utf8BOM -NoTypeInformation
'PASS 27 paired runs with exact archived baseline, same denominators and no protected frame below 1 µW'

