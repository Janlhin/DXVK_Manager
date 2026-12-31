#requires -Version 7.4
<#
    DXVK Version Manager (Python) 启动器。
    流程：选择 Python → 在仓库根准备 .venv → 安装 PySide6/Pillow → 启动 main.py。
    日志写入仓库根，出错时回显末尾并保留窗口。

    用法：
      pwsh -NoLogo -NoProfile -File ./scripts/启动.ps1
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
try { $Host.UI.RawUI.WindowTitle = 'DXVK Version Manager (Python)' } catch { }

$InstallLog = Join-Path $RepoRoot '安装日志.txt'
$LaunchLog  = Join-Path $RepoRoot '启动日志.txt'
$VenvPy     = Join-Path $RepoRoot '.venv\Scripts\python.exe'

function Invoke-Logged {
    param(
        [Parameter(Mandatory = $true)][string]$Exe,
        [string[]]$ArgList = @(),
        [Parameter(Mandatory = $true)][string]$LogFile,
        [switch]$Append
    )
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Exe @ArgList 2>&1 | Out-File -FilePath $LogFile -Encoding utf8NoBOM -Append:$Append
        return $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Show-LogTail {
    param([string]$Path, [int]$Lines = 30)
    if (Test-Path -LiteralPath $Path) {
        Write-Host '============================================'
        Get-Content -LiteralPath $Path -Encoding utf8 -Tail $Lines
        Write-Host '============================================'
    }
}

function Wait-IfInteractive {
    if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Read-Host '按回车键退出' | Out-Null
    }
}

# Python 统一表示为「可执行文件 + 版本前缀参数」，例如 py + -3.13。
# Pillow>=13.0.0 与 requires-python >=3.11 要求解释器不低于 3.11。
function Test-Python {
    param([string]$Exe, [string[]]$Pre = @())
    if (-not (Get-Command $Exe -ErrorAction SilentlyContinue)) { return $false }
    $probe = @() + $Pre + @('-c', 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)')
    & $Exe @probe 2>$null
    return ($LASTEXITCODE -eq 0)
}

$PyExe = $null
$PyPre = @()

if (Test-Path -LiteralPath $VenvPy) {
    if (Test-Python -Exe $VenvPy) {
        $PyExe = $VenvPy
    } else {
        Write-Host '[错误] 现有 .venv 的 Python 版本低于 3.11。'
        Write-Host '请删除 .venv 后重新运行本脚本，以使用 Python 3.11+ 重建。'
        Wait-IfInteractive
        exit 1
    }
} else {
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
}

if (-not $PyExe) {
    Write-Host '[错误] 未找到 Python 3.11 或更高版本。'
    Write-Host '请到 https://www.python.org/downloads 安装，并勾选 "Add python.exe to PATH"。'
    Write-Host '安装完成后重新运行本脚本。'
    Wait-IfInteractive
    exit 1
}

$shown = if ($PyPre.Count) { "$PyExe $($PyPre -join ' ')" } else { $PyExe }
Write-Host "使用 Python：$shown"

if (-not (Test-Path -LiteralPath $VenvPy)) {
    Write-Host ''
    Write-Host '[准备] 创建仓库根目录下的虚拟环境 .venv（首次，约几秒）...'
    Invoke-Logged -Exe $PyExe -ArgList (@() + $PyPre + @('-m', 'venv', '.venv')) -LogFile $InstallLog -Append | Out-Null
    if (-not (Test-Path -LiteralPath $VenvPy)) {
        Write-Host ''
        Write-Host '[错误] 创建虚拟环境失败，详情见 安装日志.txt：'
        Show-LogTail -Path $InstallLog
        Wait-IfInteractive
        exit 1
    }
}
Write-Host "使用环境：$VenvPy"

& $VenvPy -c 'import PySide6' 2>$null
$hasPySide = ($LASTEXITCODE -eq 0)
& $VenvPy -c 'import PIL' 2>$null
$hasPillow = ($LASTEXITCODE -eq 0)
if (-not $hasPySide -or -not $hasPillow) {
    $missing = @()
    if (-not $hasPySide) { $missing += 'PySide6' }
    if (-not $hasPillow) { $missing += 'Pillow' }
    Write-Host ''
    Write-Host ('[准备] 安装图形界面依赖 {0}（首次需联网，约 1-2 分钟，勿关窗口）...' -f ($missing -join ' + '))
    Invoke-Logged -Exe $VenvPy -ArgList @('-m', 'pip', 'install', '--upgrade', 'pip') -LogFile $InstallLog -Append | Out-Null
    $code = Invoke-Logged -Exe $VenvPy -ArgList (@('-m', 'pip', 'install') + $missing) -LogFile $InstallLog -Append
    if ($code -ne 0) {
        Write-Host ''
        Write-Host '[错误] 依赖安装失败，多为网络或代理问题。详情见 安装日志.txt：'
        Show-LogTail -Path $InstallLog
        Write-Host '把上方内容或 安装日志.txt 发我。'
        Wait-IfInteractive
        exit 1
    }
    & $VenvPy -c 'import PySide6, PIL' 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host '[错误] 依赖安装后仍无法导入 PySide6 / Pillow，详情见 安装日志.txt：'
        Show-LogTail -Path $InstallLog
        Wait-IfInteractive
        exit 1
    }
    Write-Host '[完成] 依赖已安装。'
}

Write-Host '正在启动 DXVK Version Manager ...'
Write-Host "日志写入：$LaunchLog"

$runArgs = @('main.py') + @($args)
$code = Invoke-Logged -Exe $VenvPy -ArgList $runArgs -LogFile $LaunchLog
if ($code -ne 0) {
    Write-Host ''
    Write-Host "[异常退出 退出码 $code] 最近错误："
    Show-LogTail -Path $LaunchLog
    Write-Host '把上方内容或 启动日志.txt 发我。'
    Wait-IfInteractive
    exit $code
}
