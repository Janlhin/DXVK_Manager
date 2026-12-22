"""Windowed launcher for Windows: double-click to start without a console.

The launcher lives in ``launchers/``, so the repository root is added to
``sys.path`` before importing the package.
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from dxvk_toolkit.__main__ import main  # noqa: E402 - must follow the sys.path setup above

if __name__ == "__main__":
    raise SystemExit(main([]))
