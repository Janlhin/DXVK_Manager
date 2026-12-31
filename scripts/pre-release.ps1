#requires -Version 7.4
# 制品发布前检查：共七项结论（制品存在、摘要清单、版本号格式、变更记录与标签、
# 依赖与许可文件、疑似密钥模式、已有报告查询）。未配置查询凭据时明确标记跳过，不计为通过。
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string[]]$Artifacts,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Version
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

$script:Results = [System.Collections.Generic.List[object]]::new()

function Assert-ExitCode {
    param(
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][int]$Code
    )
    if ($Code -ne 0) {
        Write-Host "[FAIL] $Label (exit $Code)" -ForegroundColor Red
        exit $Code
    }
}

function Add-Result {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][ValidateSet('PASS', 'FAIL', 'SKIP')][string]$Status,
        [Parameter(Mandatory)][string]$Detail
    )
    $script:Results.Add([pscustomobject]@{ Check = $Name; Status = $Status; Detail = $Detail })
    $color = if ($Status -eq 'PASS') { 'Green' } elseif ($Status -eq 'FAIL') { 'Red' } else { 'Yellow' }
    Write-Host ('[{0}] {1}: {2}' -f $Status, $Name, $Detail) -ForegroundColor $color
}

# 1. 制品文件存在
$existing = [System.Collections.Generic.List[string]]::new()
foreach ($artifact in $Artifacts) {
    $resolved = if ([System.IO.Path]::IsPathRooted($artifact)) { $artifact } else { Join-Path $RepoRoot $artifact }
    if (Test-Path -LiteralPath $resolved -PathType Leaf) {
        $existing.Add($resolved)
    } else {
        Write-Host ('  [FAIL] 制品缺失：{0}' -f $artifact) -ForegroundColor Red
    }
}
if ($existing.Count -eq $Artifacts.Count) {
    Add-Result '01 制品存在' 'PASS' ('{0} 个制品均存在' -f $existing.Count)
} else {
    Add-Result '01 制品存在' 'FAIL' ('缺失 {0} 个制品' -f ($Artifacts.Count - $existing.Count))
}

# 2. SHA256 清单
$hashes = [System.Collections.Generic.List[object]]::new()
if ($existing.Count -gt 0) {
    Write-Host 'SHA256 清单：'
    foreach ($path in $existing) {
        $digest = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        $rel = [System.IO.Path]::GetRelativePath($RepoRoot, $path).Replace('\', '/')
        $hashes.Add([pscustomobject]@{ Path = $path; Relative = $rel; Hash = $digest })
        Write-Host ('  {0}  {1}' -f $digest.ToLowerInvariant(), $rel)
    }
    Add-Result '02 SHA256 清单' 'PASS' ('已计算 {0} 个制品摘要' -f $hashes.Count)
} else {
    Add-Result '02 SHA256 清单' 'FAIL' '无可用制品，无法生成摘要清单'
}

# 3. 版本号格式（三段数字加可选预发布与构建元数据，数字段禁止前导零）
$versionPattern = '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-((?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*))?(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$'
if ($Version -cnotmatch $versionPattern) {
    Add-Result '03 版本号格式' 'FAIL' '版本号不符合三段式格式，或数字段含前导零'
} else {
    $core = ($Version -split '[+-]', 2)[0]
    $leadingZero = $false
    foreach ($segment in $core.Split('.')) {
        if ($segment.Length -gt 1 -and $segment.StartsWith('0')) { $leadingZero = $true }
    }
    if ($leadingZero) {
        Add-Result '03 版本号格式' 'FAIL' '数字段含前导零'
    } else {
        Add-Result '03 版本号格式' 'PASS' $Version
    }
}

# 4. CHANGELOG.md 与标签一致
$changelogPath = Join-Path $RepoRoot 'CHANGELOG.md'
$allTags = @(& git tag --list)
Assert-ExitCode 'git tag --list' $LASTEXITCODE
$exactTag = @($allTags | Where-Object { $_ -eq $Version })
$prefixedTag = @($allTags | Where-Object { $_ -eq ('v' + $Version) })
$tagFound = ($exactTag.Count -gt 0) -or ($prefixedTag.Count -gt 0)
$changelogText = ''
if (Test-Path -LiteralPath $changelogPath -PathType Leaf) {
    $changelogText = Get-Content -LiteralPath $changelogPath -Raw -Encoding UTF8
}
$sectionPattern = '(?m)^##\s+\[?v?' + [regex]::Escape($Version) + '\]?(?:\s|$|\[)'
$hasSection = [regex]::IsMatch($changelogText, $sectionPattern)
$releasedHeadings = @([regex]::Matches($changelogText, '(?m)^##\s+\[?v?([0-9]+\.[0-9]+\.[0-9]+[^\]\s]*)\]?'))
$latestReleased = if ($releasedHeadings.Count -gt 0) { $releasedHeadings[0].Groups[1].Value } else { '' }
$latestConsistent = ($latestReleased -eq '') -or ($latestReleased -eq $Version)
if ($tagFound -and $hasSection -and $latestConsistent) {
    $tagName = if ($exactTag.Count -gt 0) { $Version } else { 'v' + $Version }
    Add-Result '04 变更记录与标签' 'PASS' ('CHANGELOG.md 含 {0} 章节，标签 {1} 存在且为最新发布记录' -f $Version, $tagName)
} else {
    $reasons = [System.Collections.Generic.List[string]]::new()
    if (-not $tagFound) { $reasons.Add('标签不存在') }
    if (-not $hasSection) { $reasons.Add('CHANGELOG.md 缺少对应版本章节') }
    if (-not $latestConsistent) { $reasons.Add(('最新发布记录为 {0}' -f $latestReleased)) }
    Add-Result '04 变更记录与标签' 'FAIL' ($reasons -join '；')
}

# 5. 依赖与许可文件
$dependencyCandidates = @('requirements.txt', 'config/requirements.txt', 'pyproject.toml', 'config/pyproject.toml', 'package.json', 'package-lock.json')
$dependencyFound = @($dependencyCandidates | Where-Object { Test-Path -LiteralPath (Join-Path $RepoRoot $_) -PathType Leaf })
$licenseRequired = @('LICENSE')
$licenseAlternatives = @('docs/THIRD_PARTY_NOTICES.md', 'THIRD_PARTY_NOTICES.md')
$licenseMissing = [System.Collections.Generic.List[string]]::new(@($licenseRequired | Where-Object { -not (Test-Path -LiteralPath (Join-Path $RepoRoot $_) -PathType Leaf) }))
if (@($licenseAlternatives | Where-Object { Test-Path -LiteralPath (Join-Path $RepoRoot $_) -PathType Leaf }).Count -eq 0) {
    $licenseMissing.Add('docs/THIRD_PARTY_NOTICES.md')
}
if ($dependencyFound.Count -gt 0 -and $licenseMissing.Count -eq 0) {
    Add-Result '05 依赖与许可文件' 'PASS' ('依赖清单 {0} 项；许可文件齐全' -f $dependencyFound.Count)
} else {
    $reasons = [System.Collections.Generic.List[string]]::new()
    if ($dependencyFound.Count -eq 0) { $reasons.Add('未发现依赖清单') }
    if ($licenseMissing.Count -gt 0) { $reasons.Add(('缺少许可文件：{0}' -f ($licenseMissing -join ', '))) }
    Add-Result '05 依赖与许可文件' 'FAIL' ($reasons -join '；')
}

# 6. 制品疑似密钥模式扫描（只报告文件名，不回显命中内容）
$secretPatterns = @(
    '(?i)(?:AKIA|ASIA)[0-9A-Z]{16}',
    '(?i)gh[pousr]_[A-Za-z0-9]{36,}',
    '(?i)xox[baprs]-[A-Za-z0-9-]{10,}',
    '-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY-----',
    '(?i)(?:api[_-]?key|secret|password|token)\s*[:=]\s*["'']?[A-Za-z0-9_-]{16,}',
    '(?i)AIza[0-9A-Za-z_-]{35}'
)
$compiledPatterns = @($secretPatterns | ForEach-Object { [regex]::new($_) })
$secretHits = [System.Collections.Generic.List[string]]::new()
# 流式分块扫描，避免把数十 MB 的 exe 一次性读进内存；重叠区保证跨块模式不被截断。
$chunkSize = 1024 * 1024
$overlap = 4096
$buffer = [byte[]]::new($chunkSize + $overlap)
foreach ($entry in $hashes) {
    $stream = [System.IO.File]::OpenRead($entry.Path)
    $carryLength = 0
    $hit = $false
    try {
        while ($true) {
            $read = $stream.Read($buffer, $carryLength, $chunkSize)
            if ($read -le 0) { break }
            $total = $carryLength + $read
            $text = [System.Text.Encoding]::Latin1.GetString($buffer, 0, $total)
            foreach ($pattern in $compiledPatterns) {
                if ($pattern.IsMatch($text)) {
                    $hit = $true
                    break
                }
            }
            if ($hit) { break }
            $nextCarry = [Math]::Min($overlap, $total)
            [Array]::Copy($buffer, $total - $nextCarry, $buffer, 0, $nextCarry)
            $carryLength = $nextCarry
        }
    } finally {
        $stream.Dispose()
    }
    if ($hit) { $secretHits.Add($entry.Relative) }
}
if ($secretHits.Count -eq 0) {
    Add-Result '06 疑似密钥扫描' 'PASS' ('已扫描 {0} 个制品，未命中已知模式' -f $hashes.Count)
} else {
    Add-Result '06 疑似密钥扫描' 'FAIL' ('疑似含密钥的制品：{0}' -f ($secretHits -join ', '))
}

# 7. 按摘要查询已有报告；404 不上传；凭据未设置时明确跳过
$vtKey = $env:VT_API_KEY
if ([string]::IsNullOrWhiteSpace($vtKey)) {
    Add-Result '07 已有报告查询' 'SKIP' '未设置 VT_API_KEY，跳过查询且不上传制品；此项不计为通过'
} else {
    $vtPassed = 0
    $vtFailed = 0
    $vtSkipped = 0
    $vtErrors = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $hashes) {
        $uri = 'https://www.virustotal.com/api/v3/files/' + $entry.Hash.ToLowerInvariant()
        $response = $null
        try {
            $response = Invoke-WebRequest -Uri $uri -Headers @{ 'x-apikey' = $vtKey } -Method Get -SkipHttpErrorCheck
        } catch {
            $vtErrors.Add(('{0}: 请求异常' -f $entry.Relative))
            continue
        }
        if ($null -eq $response) {
            $vtErrors.Add(('{0}: 无响应' -f $entry.Relative))
            continue
        }
        if ($response.StatusCode -eq 200) {
            try {
                $payload = $response.Content | ConvertFrom-Json
                $stats = $payload.data.attributes.last_analysis_stats
                $malicious = [int]$stats.malicious
                $suspicious = [int]$stats.suspicious
                $harmless = [int]$stats.harmless
                $undetected = [int]$stats.undetected
                Write-Host ('  200 {0}: malicious={1} suspicious={2} harmless={3} undetected={4}' -f $entry.Relative, $malicious, $suspicious, $harmless, $undetected)
                if ($malicious -gt 0 -or $suspicious -gt 0) { $vtFailed++ } else { $vtPassed++ }
            } catch {
                $vtErrors.Add(('{0}: 响应解析失败' -f $entry.Relative))
            }
        } elseif ($response.StatusCode -eq 404) {
            Write-Host ('  404 {0}: 无已有报告，按规则不上传制品' -f $entry.Relative)
            $vtSkipped++
        } else {
            $vtErrors.Add(('{0}: HTTP {1}' -f $entry.Relative, $response.StatusCode))
        }
    }
    if ($vtErrors.Count -gt 0 -or $vtFailed -gt 0) {
        Add-Result '07 已有报告查询' 'FAIL' ('异常 {0} 项；有检出 {1} 项；404 跳过 {2} 项' -f $vtErrors.Count, $vtFailed, $vtSkipped)
    } elseif ($hashes.Count -gt 0 -and $vtPassed -eq $hashes.Count) {
        Add-Result '07 已有报告查询' 'PASS' ('{0} 个制品已有报告且无检出' -f $vtPassed)
    } else {
        Add-Result '07 已有报告查询' 'SKIP' ("无可用已有报告（404 跳过 {0} 项），未上传制品；此项不计为通过" -f $vtSkipped)
    }
}

Write-Host '== 发布前检查结论汇总（七项）=='
$script:Results | Format-Table -AutoSize | Out-String | Write-Host
$failCount = @($script:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
$skipCount = @($script:Results | Where-Object { $_.Status -eq 'SKIP' }).Count
if ($failCount -gt 0 -or $skipCount -gt 0) {
    Write-Host ('pre-release: 未通过（FAIL {0} 项，SKIP {1} 项）' -f $failCount, $skipCount) -ForegroundColor Red
    exit 1
}
Write-Host 'pre-release: 七项全部通过'
exit 0
