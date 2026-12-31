#requires -Version 7.4
# 按白名单核对仓库一级条目；出现额外或缺失条目即非零退出。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

$allowed = @(
    'README.md', 'AGENTS.md', 'DECISIONS.md', 'TASKS.md', 'MANIFEST.md',
    'LICENSE', 'CHANGELOG.md', 'package.json', 'package-lock.json',
    '.gitignore', '.github', '.python-version', '.npmrc', 'main.py',
    'assets', 'docs', 'dxvk_toolkit', 'tests', 'config', 'scripts',
    'launchers', 'packaging'
)
# 与 .gitignore 对齐：工作区元数据、运行缓存、日志与打包产物不属于交付物。
$ignored = @(
    '.git', '.venv', 'venv', 'venv_build', 'dist', 'node_modules',
    '.pytest_cache', '.ruff_cache', '.coverage', 'htmlcov', 'build', 'nul',
    '启动日志.txt', '安装日志.txt', '诊断日志.txt'
)
$ignoredPatterns = @('*.log', '*.exe')
function Test-Ignored([string]$Name) {
    if ($ignored -contains $Name) { return $true }
    foreach ($pattern in $ignoredPatterns) {
        if ($Name -like $pattern) { return $true }
    }
    return $false
}
$actual = @(Get-ChildItem -LiteralPath $RepoRoot -Force |
    Where-Object { -not (Test-Ignored $_.Name) } |
    Select-Object -ExpandProperty Name)
$extra = @($actual | Where-Object { $allowed -notcontains $_ })
$missing = @($allowed | Where-Object { $actual -notcontains $_ })

if ($extra.Count -gt 0 -or $missing.Count -gt 0) {
    Write-Host '[FAIL] 仓库根布局与白名单不一致：'
    foreach ($name in $extra) { Write-Host "  - 多余: $name" }
    foreach ($name in $missing) { Write-Host "  - 缺失: $name" }
    exit 1
}

Write-Host 'root-layout: OK'
exit 0
