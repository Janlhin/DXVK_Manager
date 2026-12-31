#requires -Version 7.4
# 唯一验收入口：从仓库根依次运行全部检查，任一步非零即退出。
# GUI 冒烟需要显示环境，不在必过门禁内。
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$env:PYTHONIOENCODING = 'utf-8'

$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $RepoRoot

function Test-DevPython {
    param([string]$Exe, [string[]]$Pre = @())
    $probe = @() + $Pre + @('-c', 'import sys; assert sys.version_info >= (3, 11); import pytest, ruff, pyright')
    & $Exe @probe 2>$null
    return ($LASTEXITCODE -eq 0)
}

# 启动.ps1 创建的 .venv 只含运行时 GUI 依赖；仅当它具备开发依赖时才选用。
$PyExe = ''
$PyArgs = @()
$candidates = @()
$venvPython = Join-Path $RepoRoot '.venv\Scripts\python.exe'
if (Test-Path -LiteralPath $venvPython) {
    $candidates += @{ Exe = $venvPython; Pre = @() }
}
if ($null -ne (Get-Command py -ErrorAction SilentlyContinue)) {
    $candidates += @{ Exe = 'py'; Pre = @('-3') }
}
$candidates += @{ Exe = 'python'; Pre = @() }
foreach ($candidate in $candidates) {
    if (Test-DevPython -Exe $candidate.Exe -Pre $candidate.Pre) {
        $PyExe = $candidate.Exe
        $PyArgs = @() + $candidate.Pre
        break
    }
}
if (-not $PyExe) {
    Write-Host '[错误] 未找到含开发依赖（pytest / ruff / pyright）的 Python 3.11+ 解释器。'
    Write-Host '请安装开发依赖：python -m pip install -r config/requirements-dev.txt'
    exit 1
}
Write-Host ("interpreter: {0} {1}" -f $PyExe, ($PyArgs -join ' '))

function Assert-Step([string]$Label) {
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[FAIL] $Label" -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Write-Host '== ruff: 静态检查（零警告）=='
& $PyExe @PyArgs -m ruff check . --config config/pyproject.toml
Assert-Step 'ruff'

Write-Host '== pyright: 类型检查（门禁为 0 errors）=='
# 不加 --warnings：缺少可选图形依赖时仅产生 import warning，不应让门禁恒失败。
& $PyExe @PyArgs -m pyright -p config/pyrightconfig.json
Assert-Step 'pyright'

Write-Host '== pytest: 全量核心套件（无 PySide6 时相关用例自动跳过）=='
& $PyExe @PyArgs -m pytest tests -q -c config/pyproject.toml
Assert-Step 'pytest'

Write-Host '== qml: 静态结构与词条基线（纯标准库）=='
& $PyExe @PyArgs tests/qml_check.py
Assert-Step 'qml-check'

Write-Host '== i18n: 英文词库与源码一致（纯标准库）=='
# 词库必须与源码同步：组件拆分会改变词条上下文，漏改会静默留下未翻译文本。
& $PyExe @PyArgs tests/i18n_fill.py --check
Assert-Step 'i18n-check'

Write-Host '== qml: 组件级离屏加载（需 PySide6，缺失时跳过）=='
& $PyExe @PyArgs -c 'import PySide6' 2>$null
if ($LASTEXITCODE -eq 0) {
    & $PyExe @PyArgs tests/qml_components.py
    Assert-Step 'qml-components'
} else {
    Write-Host '[skip] 未安装 PySide6，跳过组件级 QML 加载'
}

Write-Host '== golden: 配置层金标准（逐字节比对）=='
& $PyExe @PyArgs tests/test_conf_golden.py
Assert-Step 'golden'

Write-Host '== baseline: 脚本与仓库根布局 =='
& (Join-Path $PSScriptRoot 'check-script-baseline.ps1')
Assert-Step 'script-baseline'
& (Join-Path $PSScriptRoot 'check-root-layout.ps1')
Assert-Step 'root-layout'

Write-Host '== docs: 文档结构与链接校验 =='
& (Join-Path $PSScriptRoot 'verify-docs.ps1')
Assert-Step 'verify-docs'

Write-Host '== disclosure: 对外表述扫描 =='
& (Join-Path $PSScriptRoot 'check-disclosure.ps1')
Assert-Step 'disclosure'

Write-Host 'verify: ruff + pyright + pytest + qml + i18n + golden + baseline + docs + disclosure OK'
exit 0
