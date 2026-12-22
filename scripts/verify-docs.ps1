#requires -Version 7.4
# 文档结构校验：仓库内 Markdown 全部经三项 npm 工具检查；并校验格式唯一性与单一规则载体。
# 所需根目录 npm devDependencies（以 npx --no -- 调用）：
#   markdownlint-cli2
#   remark-cli
#   remark-validate-links
#   markdown-link-check
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

$ExcludedDirs = @('.git', 'node_modules', '.venv', '.pytest_cache', '.ruff_cache', '__pycache__', 'dist', 'build')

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

function Resolve-PhysicalPath {
    param([Parameter(Mandatory)][string]$Path)
    $full = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($full)
    $relative = $full.Substring($root.Length)
    $parts = @($relative -split '[\\/]' | Where-Object { $_ -ne '' })
    $current = $root
    foreach ($part in $parts) {
        $current = Join-Path -Path $current -ChildPath $part
        $item = Get-Item -LiteralPath $current -Force -ErrorAction SilentlyContinue
        if ($null -eq $item) { continue }
        $target = $item.ResolveLinkTarget($true)
        if ($null -ne $target) {
            $current = $target.FullName
        }
    }
    return [System.IO.Path]::GetFullPath($current)
}

function Get-CandidateFiles {
    param([string[]]$Extensions)
    $extSet = [System.Collections.Generic.HashSet[string]]::new([string[]]$Extensions, [System.StringComparer]::OrdinalIgnoreCase)
    $found = [System.Collections.Generic.List[object]]::new()
    foreach ($item in @(Get-ChildItem -LiteralPath $RepoRoot -Recurse -File -Force)) {
        $relativeParts = @($item.FullName.Substring($RepoRoot.Length) -split '[\\/]' | Where-Object { $_ -ne '' })
        $skip = $false
        for ($i = 0; $i -lt ($relativeParts.Count - 1); $i++) {
            if ($ExcludedDirs -contains $relativeParts[$i]) { $skip = $true; break }
        }
        if ($skip) { continue }
        if (-not $extSet.Contains($item.Extension)) { continue }
        $found.Add($item)
    }
    return $found
}

$mdFiles = @(Get-CandidateFiles -Extensions @('.md'))
if ($mdFiles.Count -eq 0) {
    Write-Host '[FAIL] 未发现任何 Markdown 文件' -ForegroundColor Red
    exit 1
}
$mdTargets = @($mdFiles | ForEach-Object {
    [System.IO.Path]::GetRelativePath($RepoRoot, $_.FullName).Replace('\', '/')
} | Sort-Object)
Write-Host ('Markdown 文件数：{0}' -f $mdTargets.Count)

Write-Host '== markdownlint-cli2 =='
& npx --no -- markdownlint-cli2 --config config/.markdownlint-cli2.jsonc @mdTargets
Assert-ExitCode 'markdownlint-cli2' $LASTEXITCODE

Write-Host '== remark-validate-links =='
& npx --no -- remark --frail --use remark-validate-links @mdTargets
Assert-ExitCode 'remark-validate-links' $LASTEXITCODE

Write-Host '== markdown-link-check =='
& npx --no -- markdown-link-check @mdTargets
Assert-ExitCode 'markdown-link-check' $LASTEXITCODE

$violations = [System.Collections.Generic.List[string]]::new()

$docFiles = @(Get-CandidateFiles -Extensions @('.md', '.adoc', '.asciidoc'))
$stems = @{}
foreach ($f in $docFiles) {
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
    $rel = [System.IO.Path]::GetRelativePath($RepoRoot, $f.FullName).Replace('\', '/')
    if (-not $stems.ContainsKey($stem)) {
        $stems[$stem] = [System.Collections.Generic.List[string]]::new()
    }
    $stems[$stem].Add($rel)
}
foreach ($entry in $stems.GetEnumerator()) {
    $exts = @($entry.Value | ForEach-Object { [System.IO.Path]::GetExtension($_) } | Select-Object -Unique)
    if ($exts.Count -gt 1) {
        $violations.Add(('同名不同格式文档并存（{0}）：{1}' -f $entry.Key, ($entry.Value -join ', ')))
    }
}

$agentsPath = Join-Path $RepoRoot 'AGENTS.md'
if (-not (Test-Path -LiteralPath $agentsPath -PathType Leaf)) {
    $violations.Add('AGENTS.md 缺失')
    $agentsPhysical = ''
} else {
    $lineCount = @(Get-Content -LiteralPath $agentsPath -Encoding UTF8).Count
    if ($lineCount -gt 150) {
        $violations.Add(('AGENTS.md 行数 {0} 超过 150' -f $lineCount))
    }
    $agentsPhysical = Resolve-PhysicalPath -Path $agentsPath
}

$forbiddenNames = @('CLAUDE.md', '.cursorrules', 'copilot-instructions.md')
foreach ($f in @(Get-ChildItem -LiteralPath $RepoRoot -Recurse -File -Force)) {
    $relativeParts = @($f.FullName.Substring($RepoRoot.Length) -split '[\\/]' | Where-Object { $_ -ne '' })
    $skip = $false
    for ($i = 0; $i -lt ($relativeParts.Count - 1); $i++) {
        if ($ExcludedDirs -contains $relativeParts[$i]) { $skip = $true; break }
    }
    if ($skip) { continue }
    if ($forbiddenNames -notcontains $f.Name) { continue }
    $physical = Resolve-PhysicalPath -Path $f.FullName
    if ($agentsPhysical -ne '' -and $physical -eq $agentsPhysical) { continue }
    $violations.Add(('存在独立规则副本：{0}' -f [System.IO.Path]::GetRelativePath($RepoRoot, $f.FullName).Replace('\', '/')))
}

foreach ($v in $violations) {
    Write-Host "[FAIL] $v" -ForegroundColor Red
}
if ($violations.Count -gt 0) {
    Write-Host ('verify-docs: {0} 项结构检查失败' -f $violations.Count) -ForegroundColor Red
    exit 1
}
Write-Host 'verify-docs: 全部检查通过'
exit 0
