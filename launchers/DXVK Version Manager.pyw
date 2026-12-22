"""Windowed launcher for Windows: double-click to start without a console.

The package lives at the repository root, one level above this file, so the
root is added to sys.path explicitly. The virtualenv is also prepared at that
root by the PowerShell launcher.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VENV_PYW = ROOT / ".venv" / "Scripts" / "pythonw.exe"
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from dxvk_toolkit.__main__ import main  # noqa: E402 - root must be on sys.path first

if __name__ == "__main__":
    raise SystemExit(main([]))
