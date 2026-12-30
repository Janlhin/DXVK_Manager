#requires -Version 7.4
# 对外披露扫描：检查工作区与暂存区改动、最近一次提交信息，以及 scripts/ 与 .github/ 内容。
# 待查词表来自环境变量 GATE_DISCLOSURE_TERMS（分号分隔，默认空）；为空时只检查结构性残留标记。
# 命中只报告位置与类别，不回显命中文本。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

$script:Violations = [System.Collections.Generic.List[object]]::new()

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

function Add-MatchCheck {
    param(
        [Parameter(Mandatory)][string]$Location,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)][int]$LineNumber,
        [Parameter(Mandatory)][object[]]$Rules
    )
    foreach ($rule in $Rules) {
        if ([regex]::IsMatch($Text, $rule.Pattern)) {
            $script:Violations.Add([pscustomobject]@{
                Location = $Location
                Line     = $LineNumber
                Rule     = $rule.Name
            })
            return
        }
    }
}

function Convert-GitDiffPath {
    param([Parameter(Mandatory)][string]$Raw)
    $value = $Raw.Trim()
    if ($value.StartsWith('"') -and $value.EndsWith('"') -and $value.Length -ge 2) {
        $inner = $value.Substring(1, $value.Length - 2)
        $builder = [System.Text.StringBuilder]::new()
        for ($i = 0; $i -lt $inner.Length; $i++) {
            $ch = $inner[$i]
            if ($ch -eq '\' -and $i + 1 -lt $inner.Length) {
                $i++
                $next = $inner[$i]
                switch ($next) {
                    'n' { [void]$builder.Append("`n") }
                    't' { [void]$builder.Append("`t") }
                    'r' { [void]$builder.Append("`r") }
                    'a' { [void]$builder.Append([char]7) }
                    'b' { [void]$builder.Append([char]8) }
                    'f' { [void]$builder.Append([char]12) }
                    'v' { [void]$builder.Append([char]11) }
                    '"' { [void]$builder.Append('"') }
                    '\' { [void]$builder.Append('\') }
                    default {
                        if ($next -match '^[0-7]{1,3}$') {
                            [void]$builder.Append([char][Convert]::ToInt32($next, 8))
                        } else {
                            [void]$builder.Append('\').Append($next)
                        }
                    }
                }
            } else {
                [void]$builder.Append($ch)
            }
        }
        $value = $builder.ToString()
    }
    if ($value.StartsWith('b/')) { $value = $value.Substring(2) }
    return $value
}

function Invoke-DiffScan {
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$DiffLines,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][object[]]$Rules
    )
    $file = ''
    $newLine = 0
    foreach ($line in $DiffLines) {
        if ($line -match '^\+\+\+ (.+)$') {
            $raw = $Matches[1].Trim()
            $file = if ($raw -eq '/dev/null' -or $raw -eq '"/dev/null"') { '' } else { Convert-GitDiffPath $raw }
            $newLine = 0
            continue
        }
        if ($line -match '^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@') {
            $newLine = [int]$Matches[1] - 1
            continue
        }
        if ($line.StartsWith('+++')) { continue }
        if ($line.StartsWith('+')) {
            $newLine++
            if ($file -ne '') {
                Add-MatchCheck -Location "$Source/$file" -Text $line.Substring(1) -LineNumber $newLine -Rules $Rules
            }
        } elseif ($line.StartsWith(' ')) {
            $newLine++
        }
    }
}

$suffixA = 'ad' + 'oc'
$suffixB = 'asciidoc'
$pathPattern = '(?i)\b[0-9a-z]{6}_[0-9a-z_-]+\.(?:' + $suffixA + '|' + $suffixB + ')\b'
$directiveA = 'xref' + ':'
$directiveB = 'include:' + ':'
$directivePattern = '(?i)(?:' + [regex]::Escape($directiveA) + '|' + [regex]::Escape($directiveB) + ')'

$rules = [System.Collections.Generic.List[object]]::new()
$rules.Add([pscustomobject]@{ Name = 'structural-path'; Pattern = $pathPattern })
$rules.Add([pscustomobject]@{ Name = 'structural-directive'; Pattern = $directivePattern })

$rawTerms = if ($null -ne $env:GATE_DISCLOSURE_TERMS) { [string]$env:GATE_DISCLOSURE_TERMS } else { '' }
$terms = @($rawTerms -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 } | Select-Object -Unique)
foreach ($term in $terms) {
    $rules.Add([pscustomobject]@{ Name = 'term'; Pattern = [regex]::Escape($term) })
}
$activeRules = @($rules.ToArray())

$workingDiff = @(& git -c core.quotePath=false diff --no-color --unified=0)
Assert-ExitCode 'git diff' $LASTEXITCODE
Invoke-DiffScan -DiffLines $workingDiff -Source 'worktree' -Rules $activeRules

$stagedDiff = @(& git -c core.quotePath=false diff --cached --no-color --unified=0)
Assert-ExitCode 'git diff --cached' $LASTEXITCODE
Invoke-DiffScan -DiffLines $stagedDiff -Source 'index' -Rules $activeRules

$commitLines = @(& git log -1 --format=%B | ForEach-Object { [string]$_ })
Assert-ExitCode 'git log -1' $LASTEXITCODE
for ($i = 0; $i -lt $commitLines.Count; $i++) {
    Add-MatchCheck -Location 'HEAD commit message' -Text $commitLines[$i] -LineNumber ($i + 1) -Rules $activeRules
}

foreach ($dir in @('scripts', '.github')) {
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force)) {
        $rel = [System.IO.Path]::GetRelativePath($RepoRoot, $f.FullName).Replace('\', '/')
        $lines = @(Get-Content -LiteralPath $f.FullName -Encoding UTF8 | ForEach-Object { [string]$_ })
        for ($i = 0; $i -lt $lines.Count; $i++) {
            Add-MatchCheck -Location $rel -Text $lines[$i] -LineNumber ($i + 1) -Rules $activeRules
        }
    }
}

Write-Host ('check-disclosure: 附加词表条目数 {0}' -f $terms.Count)
if ($script:Violations.Count -gt 0) {
    foreach ($v in $script:Violations) {
        Write-Host ('[FAIL] {0}:{1} ({2})' -f $v.Location, $v.Line, $v.Rule) -ForegroundColor Red
    }
    Write-Host '修复提示：将上述位置改写为可验证的行为描述与验收条件，移除相关路径、编号与原文引用，且不要转存到其他文件。' -ForegroundColor Yellow
    exit 1
}
Write-Host 'check-disclosure: 未发现受限披露'
exit 0
