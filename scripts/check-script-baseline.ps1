#requires -Version 7.4
# 扫描仓库内的脚本形态与命令调用约束；发现禁止项即非零退出。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

$skipDirs = @('.git', '.venv', 'node_modules', '__pycache__', '.pytest_cache', '.ruff_cache')
$files = @(Get-ChildItem -LiteralPath $RepoRoot -Recurse -File -Force | Where-Object {
    $relative = $_.FullName.Substring($RepoRoot.Length).TrimStart([char]'\', [char]'/')
    $parts = $relative -split '[\\/]'
    -not ($parts | Where-Object { $skipDirs -contains $_ })
})

# 禁止任何命令行脚本形态留在仓库内。
$badScriptFiles = @($files | Where-Object { $_.Extension -in @('.cmd', '.bat') })

# 禁止项目代码与 CI 调用旧命令解释器；片段拼接避免扫描器匹配自身。
$forbidden = @(
    ('cmd' + ' /c'),
    ('cmd.exe' + ' /c'),
    ('powershell' + '.exe'),
    ('shell:' + ' cmd'),
    ('shell:' + ' powershell')
)
$scanExtensions = @('.ps1', '.py', '.pyw', '.spec', '.yml', '.yaml', '.json', '.js', '.toml')
$textFiles = @($files | Where-Object {
    ($scanExtensions -contains $_.Extension) -or ($_.Name -eq '.npmrc')
})

$hits = @()
foreach ($file in $textFiles) {
    foreach ($fragment in $forbidden) {
        $found = Select-String -LiteralPath $file.FullName -SimpleMatch -Pattern $fragment -CaseSensitive:$false
        foreach ($item in $found) {
            $relative = $file.FullName.Substring($RepoRoot.Length).TrimStart([char]'\', [char]'/')
            $hits += ('{0}:{1}: {2}' -f $relative, $item.LineNumber, $item.Line.Trim())
        }
    }
}

if ($badScriptFiles.Count -gt 0 -or $hits.Count -gt 0) {
    Write-Host '[FAIL] 发现禁止的脚本文件或命令调用：'
    foreach ($file in $badScriptFiles) {
        Write-Host ('  - {0}' -f $file.FullName.Substring($RepoRoot.Length).TrimStart([char]'\', [char]'/'))
    }
    foreach ($hit in $hits) {
        Write-Host "  - $hit"
    }
    exit 1
}

Write-Host 'script-baseline: OK'
exit 0
