param(
    [string] $Repo = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
)
$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$stage4 = '研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/结果'
$stage5 = '研究/阶段五_物理标定与接收链_20261130/结果'
$review = '研究/独立复核_接管后四项_20261201'
$git = Join-Path (Split-Path -Qualifier $Repo) 'Git/cmd/git.exe'
$inputFiles = [Collections.Generic.List[string]]::new()

function Read-Archive([string] $relativePath) {
    $inputFiles.Add($relativePath)
    Import-Csv -LiteralPath (Join-Path $Repo $relativePath)
}

function Column-Mean($rows, [string] $column) {
    $sum = 0.0
    foreach ($row in $rows) {
        $sum += [double]::Parse($row.$column, $culture)
    }
    $sum / $rows.Count
}

$p5 = @(Read-Archive "$stage5/5m静态CIR与BER.csv" | Where-Object { [double]$_.radius_m -eq .00055 })
$ledger = @(Read-Archive "$stage5/5m静态MC功率账本.csv")
$covariance = @(Read-Archive "$stage4/跨帧协方差与散射差.csv")
$groups = @(Read-Archive "$stage4/逐帧验收与MC组数.csv")
if ($p5.Count -ne 1 -or $ledger.Count -ne 3 -or $groups.Count -ne 300) { throw '阶段四或阶段五归档规模不符。' }
$p5Total = [double]$p5[0].total_on_w
$p5Ballistic = [double]$p5[0].ballistic_w
$p5Scatter = [double]$p5[0].scatter_w
if ([math]::Abs($p5Total-$p5Ballistic-$p5Scatter) -gt 1e-16) { throw '阶段五分量功率之和不一致。' }
if ([math]::Abs((Column-Mean $ledger 'circle_scattered_w_2')-$p5Scatter) -gt 1e-16) { throw '阶段五散射功率与 MC 账本不一致。' }
$hits = ($ledger | Measure-Object circle_scattered_hits_2 -Sum).Sum
$parents = ($ledger | Measure-Object packets -Sum).Sum
if ($hits -ne [int]$p5[0].scatter_arrivals) { throw '阶段五散射命中数口径不一致。' }

$powerRows = foreach ($seed in 638000..638002) {
    $rows = @(Read-Archive "$stage4/序列${seed}_ABC功率与形态.csv")
    $times = foreach ($case in 'A','B','C') {
        $block = @($rows | Where-Object { $_.case -eq $case -and [int]$_.seed -eq $seed })
        if ($block.Count -ne 100 -or (Compare-Object (1..100) @($block | ForEach-Object { [int]$_.frame }))) {
            throw "种子 $seed 工况 $case 的帧编号缺失、重复或异常。"
        }
        Column-Mean $block 'R055_W'
    }
    $a,$b,$c = $times
    $noise = @($covariance | Where-Object { [int]$_.seed -eq $seed -and $_.region -eq 'R055_W' })
    if ($noise.Count -ne 1 -or [math]::Abs(($c-$b)-[double]$noise[0].physical_proxy_mean_delta_W) -gt 1e-16) {
        throw "种子 $seed 的 C−B 与归档跨帧统计不一致。"
    }
    $seedGroups = @($groups | Where-Object { [int]$_.seed -eq $seed })
    if ($seedGroups.Count -ne 100) { throw "种子 $seed 的 MC 组数记录不全。" }
    [pscustomobject]@{
        seed = $seed
        frames = 100
        frames_with_6_mc_groups = @($seedGroups | Where-Object mc_groups -eq '6').Count
        p5_static_total_uW = $p5Total*1e6
        p5_static_ballistic_uW = $p5Ballistic*1e6
        p5_static_scatter_nW = $p5Scatter*1e9
        p5_mc_parent_packets = $parents
        p5_aperture_scatter_hits = $hits
        p5_scatter_rse_pct = [double]$p5[0].scatter_RSE_percent
        p5_ook_bits = [int]$p5[0].bits
        p4_A_total_uW = $a*1e6
        p4_B_total_uW = $b*1e6
        p4_C_total_uW = $c*1e6
        reference_offset_A_minus_p5_nW = ($a-$p5Total)*1e9
        ballistic_B_minus_A_uW = ($b-$a)*1e6
        scatter_C_minus_B_nW = ($c-$b)*1e9
        scatter_C_minus_B_mc_temporal_rms_nW = [math]::Sqrt([double]$noise[0].MC_temporal_variance_W2)*1e9
        p5_above_C_pct_relative_to_C = ($p5Total/$c-1)*100
        C_below_p5_pct_relative_to_p5 = (1-$c/$p5Total)*100
    }
}
$powerRows | Export-Csv -LiteralPath (Join-Path $PSScriptRoot '小孔径口径复算.csv') -NoTypeInformation -Encoding utf8
$rechecks = foreach ($name in '01_R3T_重算核对表.csv','01b_R3T_阶段六对照.csv','02a_R2C_相机记录核对.csv','T0_时序与指纹核对.csv') {
    $rows = @(Read-Archive "$review/$name")
    foreach ($row in $rows | Where-Object result -ne '一致') {
        [pscustomobject]@{source=$name; item=$row.item; reported=$row.reported; recomputed=$row.recomputed; result=$row.result}
    }
    Write-Host "$name rows=$($rows.Count) differences=$(@($rows | Where-Object result -ne '一致').Count)"
}
$rechecks | Export-Csv -LiteralPath (Join-Path $PSScriptRoot '独立复核差异.csv') -NoTypeInformation -Encoding utf8

$categories = [ordered]@{
    '研究/动态散射_R3_估计器验证/r3_export_handoff.m' = '移交导出脚本'
    '研究/动态散射_R3_估计器验证/日志' = '运行日志'
    '研究/动态散射_R3_估计器验证/移交' = '第三方复验材料'
    '研究/动态散射修复任务书_20261130' = 'R3 任务书和首批独立复核'
    $review = 'R3-T 和 R2-C 接管复核'
}
$inventoryCommit = '4c274f7'
$tracked = @(& $git -C $Repo -c core.quotepath=false ls-tree -r --name-only $inventoryCommit)
if ($LASTEXITCODE -ne 0) { throw "读取 Git 盘点基准 $inventoryCommit 失败。" }
$inventory = foreach ($source in $categories.Keys) {
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $Repo $source) -Recurse -File | Sort-Object FullName) {
        $path = [IO.Path]::GetRelativePath($Repo,$file.FullName).Replace('\','/')
        if ($path -cin $tracked) { continue }
        $keepLocal = $file.Extension -in '.mat','.zip' -or $file.Length -ge 1048576 -or $path -match '/移交/'
        [pscustomobject]@{
            path = $path
            bytes = $file.Length
            sha256 = (Get-FileHash -LiteralPath $file.FullName).Hash
            category = $categories[$source]
            tracked_report_reference = switch ($categories[$source]) {
                '移交导出脚本' { 'R3 接管检查报告和研究索引列为未跟踪' }
                '运行日志' { 'R3 接管检查报告和研究索引提到目录' }
                '第三方复验材料' { 'R3 接管检查报告和研究索引提到目录' }
                'R3 任务书和首批独立复核' { '11-30 交接总结和研究索引引用任务书/复核目录' }
                default { '当前已提交索引未直接链接复核目录' }
            }
            recommendation = if ($keepLocal) { '留本地，登记指纹' } else { '审阅后可考虑入库' }
        }
    }
}
$inventory | Export-Csv -LiteralPath (Join-Path $PSScriptRoot '未入库材料盘点.csv') -NoTypeInformation -Encoding utf8
$inputFiles | Sort-Object -Unique | ForEach-Object {
    $file = Get-Item -LiteralPath (Join-Path $Repo $_)
    [pscustomobject]@{path=$_; bytes=$file.Length; sha256=(Get-FileHash -LiteralPath $file.FullName).Hash}
} | Export-Csv -LiteralPath (Join-Path $PSScriptRoot '输入SHA256.csv') -NoTypeInformation -Encoding utf8
Write-Host "Power rows=$($powerRows.Count) parents=$parents hits=$hits"
Write-Host "Inventory baseline=$inventoryCommit files=$($inventory.Count) bytes=$(($inventory | Measure-Object bytes -Sum).Sum)"
