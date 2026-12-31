#requires -Version 7.4
<#
    DXVK 启动诊断：生成仓库根的 诊断日志.txt 并回显结果。

    用法：
      pwsh -NoLogo -NoProfile -File ./scripts/诊断.ps1
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

# 输出统一为无 BOM 的 UTF-8。
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$env:PYTHONIOENCODING = 'utf-8'

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot
try { $Host.UI.RawUI.WindowTitle = 'DXVK 启动诊断' } catch { }

$DiagLog = Join-Path $RepoRoot '诊断日志.txt'

function Wait-IfInteractive {
    if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Read-Host '按回车键退出' | Out-Null
    }
}

function Test-Python {
    param([string]$Exe, [string[]]$Pre = @())
    if (-not (Get-Command $Exe -ErrorAction SilentlyContinue)) { return $false }
    $probe = @() + $Pre + @('-c', 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)')
    & $Exe @probe 2>$null
    return ($LASTEXITCODE -eq 0)
}

function Invoke-Logged {
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [string[]]$ArgList = @(),
        [Parameter(Mandatory = $true)][string]$LogFile
    )
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Exe @ArgList 2>&1 | Out-File -FilePath $LogFile -Encoding utf8NoBOM
        return $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
}

$PyExe = $null
$PyPre = @()

$candidates = @(
    @{ Exe = 'py';      Pre = @('-3.13') },
    @{ Exe = 'py';      Pre = @('-3.12') },
    @{ Exe = 'py';      Pre = @('-3.11') },
    @{ Exe = 'python';  Pre = @() },
    @{ Exe = 'python3'; Pre = @() }
)
foreach ($candidate in $candidates) {
    if (Test-Python -Exe $candidate.Exe -Pre $candidate.Pre) {
        $PyExe = $candidate.Exe
        $PyPre = @() + $candidate.Pre
        break
    }
}

if (-not $PyExe) {
    Write-Host '[错误] 未找到 Python 3.11 或更高版本。'
    Write-Host '请到 https://www.python.org/downloads 安装，并勾选 "Add python.exe to PATH"。'
    Wait-IfInteractive
    exit 1
}

$shown = if ($PyPre.Count) { "$PyExe $($PyPre -join ' ')" } else { $PyExe }
Write-Host "使用 Python：$shown"

Write-Host '正在生成诊断日志（如需联网安装会一并尝试）...'
$diagArgs = @() + $PyPre + @('scripts/诊断.py', '--python', $PyExe)
if ($PyPre.Count) { $diagArgs += @('--python-pre') + $PyPre }
Invoke-Logged -Exe $PyExe -ArgList $diagArgs -LogFile $DiagLog | Out-Null

Write-Host ''
Write-Host '===== 诊断结果 ====='
if (Test-Path -LiteralPath $DiagLog) {
    Get-Content -LiteralPath $DiagLog -Encoding utf8
}
Write-Host ''
Write-Host '（已保存为 诊断日志.txt）'
Wait-IfInteractive
