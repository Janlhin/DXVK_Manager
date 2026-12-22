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
# 工作区元数据与运行缓存不属于交付物。
$ignored = @('.git', '.venv', 'node_modules', '.pytest_cache', '.ruff_cache')
$actual = @(Get-ChildItem -LiteralPath $RepoRoot -Force |
    Where-Object { $ignored -notcontains $_.Name } |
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
