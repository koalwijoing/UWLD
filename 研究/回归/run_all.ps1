param(
    [string] $Matlab = 'matlab',
    [switch] $SkipArchives,
    [switch] $KeepWorkTree
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$logRoot = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) (
    'uwld-regression-' + [Guid]::NewGuid().ToString('N')))).FullName
$tree = (New-Item -ItemType Directory -Path (Join-Path $logRoot 'copy')).FullName
New-Item -ItemType Directory -Path (Join-Path $tree '结果') | Out-Null

function Copy-ProjectItem([string] $RelativePath) {
    $source = Join-Path $project $RelativePath
    $dest = Join-Path $tree $RelativePath
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
    Copy-Item -LiteralPath $source -Destination $dest -Recurse
}

$comoving = '研究/生产光晕与真值修正方案_20261201/接入验收'
$modem = '研究/逐帧调制编码回放_20261203/脚本'
$guard = '研究/10m滤波保护修复_20261128'
$cases = '研究/5m与10m同条件验证_20261127'
$tests = @(
    @{ Name='frame_check';      Folder=$modem;    Args='root, results' },
    @{ Name='frame_gui';        Folder=$modem;    Args='root, results' },
    @{ Name='verify_comoving_gui'; Folder=$comoving; Args='' }
)
if (!$SkipArchives) {
    $tests += @(
        @{ Name='verify_comoving_legacy'; Folder=$comoving; Args="'compare'" },
        @{ Name='verify_comoving_integration'; Folder=$comoving; Args='' },
        @{ Name='verify_gui_20261127'; Folder='研究'; Args='' },
        @{ Name='verify_protected_receiver'; Folder=$guard; Args="'gui'" },
        @{ Name='frame_gui6f'; Folder=$modem; Args='root' }
    )
}

Write-Host "Regression logs: $logRoot"
Get-ChildItem -LiteralPath $project -File -Filter '*.m' | Copy-Item -Destination $tree
Copy-ProjectItem '参数'
foreach ($test in $tests) { Copy-ProjectItem "$($test.Folder)/$($test.Name).m" }
if (!$SkipArchives) {
    Copy-ProjectItem "$comoving/旧口径冻结输出.mat"
    Copy-ProjectItem '研究/动态散射阶段四短序列_20261129/结果/连续光场与统计.mat'
    Copy-ProjectItem '研究/10m通信工作区间_20261128/验证协议.json'
    foreach ($pattern in @("$cases/UWLD_20261127_193539*", "$cases/UWLD_20261127_193635*", '结果/UWLD_20261125_195750*')) {
        $matchesFound = @(Get-Item -Path (Join-Path $project $pattern) -ErrorAction SilentlyContinue)
        if ($matchesFound.Count -ne 1) { throw "Expected exactly one archived case: $pattern" }
        Copy-ProjectItem ([IO.Path]::GetRelativePath($project,$matchesFound[0].FullName))
    }
}

function ConvertTo-MatlabLiteral([string] $Path) {
    "'" + $Path.Replace("'", "''").Replace('\','/') + "'"
}

$items = @()
foreach ($test in $tests) {
    $dir = Join-Path $tree $test.Folder
    $log = Join-Path $logRoot ($test.Name + '.log')
    $testOutput = New-Item -ItemType Directory -Path (Join-Path $logRoot $test.Name)
    $batch = "root=$(ConvertTo-MatlabLiteral $tree); results=$(ConvertTo-MatlabLiteral $testOutput.FullName);" +
        " addpath(root,'-begin'); addpath($(ConvertTo-MatlabLiteral $dir),'-begin');" +
        " $($test.Name)($($test.Args)); disp('UWLD_REGRESSION_ASSERTIONS_PASSED');"
    Write-Host "Running $($test.Name)"
    & $Matlab -wait -sd $tree -batch $batch -logfile $log | Out-Host
    $exitCode = $LASTEXITCODE
    $passed = (Test-Path -LiteralPath $log) -and
        (Select-String -LiteralPath $log -SimpleMatch 'UWLD_REGRESSION_ASSERTIONS_PASSED' -Quiet)
    $status = if (!$passed) { 'FAIL' } elseif ($exitCode -ne 0) { 'EXIT_ERROR' } else { 'PASS' }
    $items += [pscustomobject]@{ Test=$test.Name; Status=$status; MatlabExit=$exitCode; Log=$log }
}
$items | Export-Csv -LiteralPath (Join-Path $logRoot 'summary.csv') -Encoding utf8 -NoTypeInformation
$items | Format-Table -AutoSize
$failed = @($items | Where-Object Status -ne 'PASS')
if (!$KeepWorkTree -and $failed.Count -eq 0) {
    $resolved = (Resolve-Path -LiteralPath $tree).Path
    if ((Split-Path -Parent $resolved) -ne $logRoot -or (Split-Path -Leaf $resolved) -ne 'copy') {
        throw "Unexpected temporary source directory: $resolved"
    }
    Remove-Item -LiteralPath $resolved -Recurse
}
if ($failed.Count -gt 0) { exit 1 }

