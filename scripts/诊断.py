"""一次性诊断：用仓库根的 .venv 安装依赖并实测能否打开窗口。"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VENV = ROOT / ".venv"
if os.name == "nt":
    VENV_PY = VENV / "Scripts" / "python.exe"
else:
    VENV_PY = VENV / "bin" / "python"

VERSION_PROBE = "import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)"


def line(s: str = "") -> None:
    print(s)


def _probe_python(cmd: list[str]) -> bool:
    try:
        subprocess.run(
            [*cmd, "-c", VERSION_PROBE],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=True,
        )
        return True
    except Exception:  # noqa: BLE001
        return False


def find_base_python(explicit: list[str] | None = None) -> list[str] | None:
    """返回可用的基础 Python 命令（含版本前缀参数）。

    优先使用调用方（诊断.ps1）已确定的解释器与 sys.executable，其次尝试
    py -3 与 PATH 上的 python/python3；全部要求 Python >= 3.11。
    """
    candidates: list[list[str]] = []
    if explicit:
        candidates.append(list(explicit))
    if sys.executable:
        candidates.append([sys.executable])
    if os.name == "nt":
        candidates.append(["py", "-3"])
        candidates.append(["py", "-3.13"])
        candidates.append(["py", "-3.12"])
        candidates.append(["py", "-3.11"])
    candidates.append(["python"])
    candidates.append(["python3"])
    for cmd in candidates:
        if _probe_python(cmd):
            return cmd
    return None


def ensure_venv(base: list[str]) -> str | None:
    if VENV_PY.exists():
        return str(VENV_PY)
    line("")
    line("=== 创建仓库根目录下的虚拟环境 .venv ===")
    try:
        subprocess.run(
            [*base, "-m", "venv", str(VENV)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=True,
        )
    except subprocess.CalledProcessError as e:
        line("[错误] 创建 .venv 失败:")
        line(e.stderr.strip() or e.stdout.strip() or str(e))
        return None
    if not VENV_PY.exists():
        line("[错误] .venv 创建后仍未找到解释器。")
        return None
    line("[OK] .venv 已创建")
    return str(VENV_PY)


def have(vpy: str, mod: str) -> bool:
    try:
        subprocess.run(
            [vpy, "-c", f"import {mod}"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=True,
        )
        print(f"[OK] {mod}")
        return True
    except Exception:  # noqa: BLE001
        print(f"[缺] {mod}")
        return False


def pip_install(vpy: str, packages: list[str]) -> bool:
    line("")
    line(f"=== 在仓库根的 .venv 内安装 {' + '.join(packages)}（需联网）===")
    try:
        r = subprocess.run(
            [vpy, "-m", "pip", "install", "--upgrade", "pip"],
            check=False,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        line(f"pip upgrade: rc={r.returncode}")
        r = subprocess.run(
            [vpy, "-m", "pip", "install", *packages],
            check=False,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
    except subprocess.TimeoutExpired:
        line("[错误] pip 安装超时（>600 秒），可能网络极慢或被拦截。")
        return False
    except Exception as e:  # noqa: BLE001
        line(f"[错误] 无法执行 pip: {e}")
        return False
    line("--- pip stderr ---")
    line(r.stderr.strip() or "(空)")
    line(f"pip 返回码: {r.returncode}")
    return r.returncode == 0


def _has_window(pid: int) -> bool:
    """Windows 下检查进程是否创建了可见的带标题顶层窗口。"""
    if os.name != "nt":
        return False
    import ctypes
    from ctypes import wintypes

    user32 = getattr(ctypes, "windll", None)
    if user32 is None:
        return False
    EnumWindowsProc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    user32.EnumWindows.argtypes = [EnumWindowsProc, wintypes.LPARAM]
    user32.EnumWindows.restype = wintypes.BOOL
    user32.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
    user32.IsWindowVisible.argtypes = [wintypes.HWND]
    user32.GetWindowTextLengthW.argtypes = [wintypes.HWND]

    found = False

    def _callback(hwnd: int, _lparam: int) -> bool:
        nonlocal found
        window_pid = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(window_pid))
        if (window_pid.value == pid and user32.IsWindowVisible(hwnd)
                and user32.GetWindowTextLengthW(hwnd) > 0):
            found = True
            return False
        return True

    user32.EnumWindows(EnumWindowsProc(_callback), 0)
    return found


def _terminate_tree(proc: subprocess.Popen[str]) -> tuple[str, str]:
    """结束进程及其子进程，并回收管道输出。"""
    if os.name == "nt":
        subprocess.run(
            ["taskkill", "/PID", str(proc.pid), "/T", "/F"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    else:
        proc.kill()
    try:
        return proc.communicate(timeout=3)
    except subprocess.TimeoutExpired:
        proc.kill()
        try:
            return proc.communicate(timeout=2)
        except Exception:  # noqa: BLE001
            return "", ""


def _print_output(out: str, err: str) -> None:
    if out.strip():
        line("--- stdout ---")
        line(out)
    if err.strip():
        line("--- stderr / 报错 ---")
        line(err)
    else:
        line("（无 stderr 输出）")


def check_window(vpy: str, timeout: float = 12.0) -> bool:
    """启动主程序并确认窗口出现；超时绝不视为成功。"""
    line("")
    line(f"=== 3. 尝试启动主程序（最多等 {int(timeout)} 秒，确认窗口是否出现）===")
    try:
        proc = subprocess.Popen(
            [vpy, str(ROOT / "main.py")],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=str(ROOT),
        )
    except Exception as e:  # noqa: BLE001
        line(f"[错误] 无法启动进程: {e}")
        return False

    deadline = time.monotonic() + timeout
    confirmed = False
    while True:
        if proc.poll() is not None:
            break
        if os.name == "nt" and _has_window(proc.pid):
            confirmed = True
            break
        if time.monotonic() >= deadline:
            break
        time.sleep(0.25)

    if confirmed:
        line("[成功] 已确认主程序窗口出现（诊断进程树已关闭）")
        _terminate_tree(proc)
        return True

    if proc.poll() is None:
        line(f"[失败] {int(timeout)} 秒内未确认窗口打开，可能卡在模态弹窗或初始化死锁，不判定为成功。")
        out, err = _terminate_tree(proc)
        _print_output(out, err)
        return False

    line(f"[失败] 进程已退出，返回码 {proc.returncode}")
    out, err = proc.communicate(timeout=3)
    _print_output(out, err)
    return False


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="DXVK 启动诊断")
    parser.add_argument(
        "--python",
        nargs="*",
        default=None,
        help="基础 Python 命令及其版本前缀参数，例如 py -3.13",
    )
    parser.add_argument(
        "--python-pre",
        nargs="*",
        default=[],
        help="与 --python 搭配使用的版本前缀参数",
    )
    args = parser.parse_args(argv)

    os.chdir(ROOT)
    line("=== 1. Python 环境 ===")
    line(f"exe : {sys.executable}")
    line(f"ver : {sys.version.split()[0]}")
    line(f"cwd : {os.getcwd()}")

    explicit = None
    if args.python:
        explicit = [*args.python, *args.python_pre]
    base = find_base_python(explicit)
    if not base:
        line("[错误] 未找到可用的 Python 3.11+ 基础解释器。")
        return
    line(f"基础 Python: {' '.join(base)}")

    vpy = ensure_venv(base)
    if not vpy:
        return
    line(f"运行环境: {vpy}")

    line("")
    line("=== 2. 依赖 ===")
    pyside = have(vpy, "PySide6")
    have(vpy, "PySide6.QtQuick")
    pillow = have(vpy, "PIL")

    if not pyside or not pillow:
        missing = []
        if not pyside:
            missing.append("PySide6")
        if not pillow:
            missing.append("Pillow")
        if not pip_install(vpy, missing):
            line("依赖安装失败，GUI 无法启动。请把上面 pip 报错发我。")
            return
        pyside = have(vpy, "PySide6")
        pillow = have(vpy, "PIL")
        if not (pyside and pillow):
            line("依赖仍未就绪。请把上面 pip 报错发我。")
            return

    if not check_window(vpy):
        return
    line("窗口确认成功。")


if __name__ == "__main__":
    try:
        main()
    except Exception:  # noqa: BLE001
        import traceback

        traceback.print_exc()
