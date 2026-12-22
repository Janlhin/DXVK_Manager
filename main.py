"""Launcher: python main.py  (or double-click a .pyw under launchers/).

The repository root is already sys.path[0] when Python runs this file, so no
path surgery is needed; the redundant insert was easy to get wrong when the
package layout changed.
"""

from __future__ import annotations

from dxvk_toolkit.__main__ import main

if __name__ == "__main__":
    raise SystemExit(main())
