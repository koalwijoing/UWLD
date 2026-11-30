$ErrorActionPreference='Stop'
$d=$PSScriptRoot
$cases=Import-Csv -LiteralPath "$d/逐光场译码根因.csv"
$word=Import-Csv -LiteralPath "$d/逐码字根因.csv"
$links=Import-Csv -LiteralPath "$d/深衰落与码字对应.csv"
$deep=Import-Csv -LiteralPath "$d/四个深衰落帧.csv"
if ($cases.Count -ne 63 -or $word.Count -ne 3108 -or $deep.Count -ne 4) { throw 'Incomplete diagnostic output' }
$groups=$word | Group-Object -AsHashTable -Property { "$($_.wave_seed)|$($_.noise_uA)|$($_.branch)" }
foreach ($row in $cases) {
    $w=@($groups["$($row.wave_seed)|$($row.noise_uA)|$($row.branch)"])
    if ($w.Count -ne [int]$row.words -or
        @($w | Where-Object { [int]$_.info_errors -gt 0 }).Count -ne [int]$row.failed_words -or
        ($w | Measure-Object info_errors -Sum).Sum -ne [long]$row.info_errors -or
        ($w | Measure-Object pre_errors -Sum).Sum -ne [long]$row.pre_errors) {
        throw 'Per-codeword totals differ'
    }
}
if (@($links | Where-Object { $_.bits_in_original_deep_frames -eq '0' -and
    ($_.original_info_errors -ne $_.repaired_info_errors -or $_.original_pre_errors -ne $_.repaired_pre_errors) }).Count -gt 0) {
    throw 'Unrelated codeword changed'
}
if (@($deep | Where-Object { [double]$_.camera_previous -ge 1 -or [double]$_.truth_previous -lt 3.7 }).Count -gt 0) {
    throw 'Deep optical frame check failed'
}
'PASS 63 arms, 3,108 codeword records, 4 optical deep fades and unchanged non-overlapping words'

