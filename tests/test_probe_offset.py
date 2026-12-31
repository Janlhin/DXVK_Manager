"""Issue #26 regression tests: DXVK banner detection at large file offsets.

Real DXVK DLLs embed their banner ~6 MB into the image (see
``fingerprint.embedded_version``), so a prefix probe misses it entirely.
These tests pin the whole-file probe in ``util.looks_like_dxvk``, the
installer root localisation and the foreign-install guard against that deep
placement, and against the tightened marker semantics ("DXVK:" is required -
a bare "DXVK" mention in a binary must not count as DXVK).
"""

from __future__ import annotations

import os
import struct
import tempfile
import unittest
from pathlib import Path

from dxvk_toolkit import installer, util
from tests.test_core import _TMP_ROOT, make_fake_pe

_BANNER = b"\x00DXVK: \x00v3.1.1\x00Build: \x00x86\x00"

# Where real DXVK hides its banner inside multi-megabyte main DLLs.
_BANNER_OFFSET = 6 * 1024 * 1024

# file_buffer (util.py) switches to mmap above this size; keep fixtures on
# both sides of the threshold so the bytes path and the mmap path are covered.
_MMAP_THRESHOLD = 8_000_000


def _write_pe_shell(buffer: bytearray) -> None:
    """Give a byte buffer a minimal but structurally valid PE image header."""
    buffer[0:2] = b"MZ"
    struct.pack_into("<I", buffer, 0x3C, 0x80)
    buffer[0x80:0x84] = b"PE\0\0"
    struct.pack_into("<H", buffer, 0x84, 0x8664)


def _deep_banner_dll(path: Path, *, total_size: int) -> Path:
    """A pseudo DLL whose only DXVK trace is a banner at ~6 MB offset."""
    buffer = bytearray(total_size)
    _write_pe_shell(buffer)
    start = _BANNER_OFFSET
    buffer[start : start + len(_BANNER)] = _BANNER
    path.write_bytes(bytes(buffer))
    return path


def _bare_dxvk_dll(path: Path, *, total_size: int = 0x1000) -> Path:
    """A pseudo DLL that merely mentions "DXVK" mid-file - no banner tag."""
    buffer = bytearray(total_size)
    _write_pe_shell(buffer)
    mention = b"\x00talks about DXVK but is not it\x00"
    start = min(_BANNER_OFFSET, total_size - len(mention))
    buffer[start : start + len(mention)] = mention
    path.write_bytes(bytes(buffer))
    return path


class LooksLikeDxvkOffsetTests(unittest.TestCase):
    """The whole-file probe must find banners that sit ~6 MB deep."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        os.environ["DXVK_MANAGER_HOME"] = str(Path(self.tmp.name) / "home")

    def tearDown(self) -> None:
        util._DXVK_PROBE_CACHE.clear()
        os.environ["DXVK_MANAGER_HOME"] = str(_TMP_ROOT)
        self.tmp.cleanup()

    def test_banner_after_six_mb_found_read_path(self) -> None:
        # Below the file_buffer mmap threshold: the plain read path.
        path = _deep_banner_dll(
            Path(self.tmp.name) / "d3d11.dll",
            total_size=_BANNER_OFFSET + 0x1000,
        )
        self.assertTrue(util.looks_like_dxvk(path))

    def test_banner_after_six_mb_found_mmap_path(self) -> None:
        # Above the mmap threshold: the probe runs on the mapped view.
        path = _deep_banner_dll(
            Path(self.tmp.name) / "d3d11.dll",
            total_size=_MMAP_THRESHOLD + _BANNER_OFFSET,
        )
        self.assertTrue(util.looks_like_dxvk(path))

    def test_bounded_prefix_probe_stays_bounded(self) -> None:
        # Callers asking for a bounded prefix probe must not be lied into a
        # hit, and a window covering the banner must find it.
        path = _deep_banner_dll(
            Path(self.tmp.name) / "d3d11.dll",
            total_size=_BANNER_OFFSET + 0x1000,
        )
        self.assertFalse(util.looks_like_dxvk(path, probe_bytes=0x1000))
        self.assertTrue(
            util.looks_like_dxvk(path, probe_bytes=_BANNER_OFFSET + len(_BANNER) + 1)
        )

    def test_bare_dxvk_mention_is_not_dxvk(self) -> None:
        # The tightened marker: a binary that only carries the four letters
        # "DXVK" (no banner tag) must not be taken for a DXVK build.
        path = _bare_dxvk_dll(Path(self.tmp.name) / "d3d11.dll")
        self.assertFalse(util.looks_like_dxvk(path))
        self.assertFalse(util.looks_like_dxvk(path, probe_bytes=0x400))


class DeepBannerRootLocalisationTests(unittest.TestCase):
    """A deep-banner DXVK DLL in the root pins the install root."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.game = base / "game"
        self.game.mkdir()
        os.environ["DXVK_MANAGER_HOME"] = str(base / "home")

    def tearDown(self) -> None:
        util._DXVK_PROBE_CACHE.clear()
        os.environ["DXVK_MANAGER_HOME"] = str(_TMP_ROOT)
        self.tmp.cleanup()

    def _bin_layout(self) -> Path:
        bin_dir = self.game / "bin"
        bin_dir.mkdir()
        exe = bin_dir / "game.exe"
        make_fake_pe(exe, 0x8664)
        with exe.open("ab") as handle:
            handle.write(b"\x00" * 0x2000)  # the real binary is the big one
        return bin_dir

    def test_root_dxvk_pins_root_even_deep(self) -> None:
        self._bin_layout()
        _deep_banner_dll(
            self.game / "d3d11.dll", total_size=_BANNER_OFFSET + 0x1000
        )
        self.assertEqual(installer.dll_dir_for(self.game), self.game)
        self.assertEqual(
            util.resolve_dll_dir(self.game, ["d3d11.dll"]), self.game
        )

    def test_non_dxvk_root_dll_does_not_pin_root(self) -> None:
        # The tightened marker at work: a root DLL that merely mentions DXVK
        # must not pin the root, so the bin layout is picked instead.
        bin_dir = self._bin_layout()
        _bare_dxvk_dll(self.game / "d3d11.dll")
        self.assertEqual(installer.dll_dir_for(self.game), bin_dir)


class DeepBannerForeignGuardTests(unittest.TestCase):
    """The foreign-install guard must catch deep-banner DXVK copies."""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        self.game = base / "game"
        self.game.mkdir()
        make_fake_pe(self.game / "game.exe", 0x8664)
        os.environ["DXVK_MANAGER_HOME"] = str(base / "home")

    def tearDown(self) -> None:
        util._DXVK_PROBE_CACHE.clear()
        os.environ["DXVK_MANAGER_HOME"] = str(_TMP_ROOT)
        self.tmp.cleanup()

    def test_deep_banner_foreign_install_blocks_blind_install(self) -> None:
        _deep_banner_dll(
            self.game / "d3d11.dll", total_size=_BANNER_OFFSET + 0x1000
        )
        result = installer.install(self.game, "dxvk", "v2.7.1", d3d_hint="Direct3D 11")
        self.assertFalse(result.success)
        self.assertIn("Adopt", result.message)

    def test_bare_dxvk_mention_does_not_trigger_the_guard(self) -> None:
        # No false positive: without a banner tag the guard stays quiet and
        # the install proceeds (and fails later on the missing cache only).
        _bare_dxvk_dll(self.game / "d3d11.dll")
        result = installer.install(self.game, "dxvk", "v2.7.1", d3d_hint="Direct3D 11")
        self.assertFalse(result.success)
        self.assertNotIn("Adopt", result.message)


if __name__ == "__main__":
    unittest.main()
