"""Windowed launcher for Windows: double-click to start without a console.

The package lives at the repository root, one level above this file, so the
root is added to sys.path explicitly. The virtualenv is also prepared at that
root by the PowerShell launcher.

The file type is associated with the *system* Python launcher, which may not
be the interpreter that has PySide6 installed. To stay self-contained we
re-launch ourselves with the project's virtualenv interpreter (also windowed)
when we detect we are not already running under it. A windowed program has no
console, so any hard failure is surfaced through a message box instead of being
silently swallowed.
"""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

SELF = Path(__file__).resolve()
ROOT = SELF.parent.parent
VENV_PYW = ROOT / ".venv" / "Scripts" / "pythonw.exe"
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))


def _using_venv_pythonw() -> bool:
    try:
        return Path(sys.executable).resolve() == VENV_PYW.resolve()
    except OSError:
        return False


def _show_error(message: str) -> None:
    try:
        import ctypes

        ctypes.windll.user32.MessageBoxW(  # type: ignore[attr-defined]
            0, message, "DXVK Version Manager", 0x10  # MB_ICONERROR
        )
    except Exception:
        pass


if not _using_venv_pythonw():
    if VENV_PYW.exists():
        # Re-launch with the virtualenv interpreter (also windowed).
        subprocess.Popen([str(VENV_PYW), str(SELF)])
        raise SystemExit(0)
    _show_error(
        "找不到项目的 Python 虚拟环境（.venv）。\n\n"
        "请先在本仓库目录运行：\n"
        "  python -m venv .venv\n"
        "  .venv\\Scripts\\pip install -r config/requirements.txt"
    )
    raise SystemExit(1)

try:
    from dxvk_toolkit.__main__ import main  # noqa: E402 - must run after the re-exec check above
except Exception as exc:  # noqa: BLE001 - windowed app has no console
    _show_error(f"启动 DXVK Version Manager 失败（导入异常）：\n\n{exc}")
    raise SystemExit(1) from exc

if __name__ == "__main__":
    try:
        raise SystemExit(main([]))
    except Exception as exc:  # noqa: BLE001 - windowed app has no console
        _show_error(f"DXVK Version Manager 运行失败：\n\n{exc}")
        raise SystemExit(1) from exc
