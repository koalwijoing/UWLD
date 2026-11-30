$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$old=Join-Path (Split-Path $root -Parent) '动态散射阶段四短序列_20261129'
$project=Split-Path (Split-Path $root -Parent) -Parent

function Compare-FileHashes($rows,$base) {
    foreach($row in $rows) {
        $file=Join-Path $base $row.file
        $hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
        [pscustomobject]@{file=$file; expected=$row.sha256; sha256=$hash; match=($hash -eq $row.sha256)}
    }
}
$prior=Compare-FileHashes (Import-Csv -LiteralPath "$old/SHA256.csv") $old
$legacy=Compare-FileHashes (Import-Csv -LiteralPath "$old/历史保护_运行后.csv") $project
$pinned=foreach($row in Import-Csv -LiteralPath "$root/输入指纹_运行前.csv") {
    $hash=(Get-FileHash -LiteralPath $row.Path -Algorithm SHA256).Hash.ToLowerInvariant()
    [pscustomobject]@{file=$row.Path; expected=$row.Hash.ToLowerInvariant(); sha256=$hash; match=($hash -eq $row.Hash)}
}
$all=@($prior)+@($legacy)+@($pinned)
$all | Export-Csv -LiteralPath "$root/输入保护复核.csv" -NoTypeInformation -Encoding utf8BOM
$mismatches=@($all | Where-Object { -not $_.match })
if($mismatches.Count -gt 0) { throw "$($mismatches.Count) input hash mismatches." }
"Checked $($all.Count) input records."

$reports=Get-ChildItem -LiteralPath $root -Recurse -File -Filter '*.md'
foreach($report in $reports) {
    foreach($link in [regex]::Matches((Get-Content -LiteralPath $report.FullName -Raw),'\]\(([^\)]+)\)')) {
        if($link.Groups[1].Value -eq 'SHA256.csv') { continue }
        if(-not (Test-Path -LiteralPath (Join-Path $report.DirectoryName $link.Groups[1].Value))) {
            throw "Broken link in $($report.Name): $($link.Groups[1].Value)"
        }
    }
}

$files=Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.Name -ne 'SHA256.csv' -and $_.Directory.Name -ne '__pycache__' }
$manifest=foreach($file in $files) {
    $name=[IO.Path]::GetRelativePath($root,$file.FullName).Replace('\','/')
    $hash=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    [pscustomobject]@{file=$name; bytes=$file.Length; sha256=$hash}
}
$manifest | Sort-Object file | Export-Csv -LiteralPath "$root/SHA256.csv" -NoTypeInformation -Encoding utf8BOM
"Archived $($manifest.Count) deliverables."



