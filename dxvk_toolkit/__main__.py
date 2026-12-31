r"""Command line entry point: launches the GUI or runs a single operation.

Examples
--------
    python -m dxvk_toolkit                      # start the window
    python -m dxvk_toolkit --scan-games         # list detected games
    python -m dxvk_toolkit --versions           # list downloadable versions
    python -m dxvk_toolkit --download v2.7.1    # fetch one version into the cache
    python -m dxvk_toolkit --install v2.7.1 --game "D:\Games\Foo"
    python -m dxvk_toolkit --restore --game "D:\Games\Foo"
    python -m dxvk_toolkit --fingerprint --game "D:\Games\Foo"
    python -m dxvk_toolkit --adopt --game "D:\Games\Foo" [--backup-system]
    python -m dxvk_toolkit --gen-conf --set hud=fps --set maxFrameRate=60 -o dxvk.conf
"""

from __future__ import annotations

import argparse
import os
import sys
import uuid
from pathlib import Path

from . import confbuild, confspec, fingerprint, installer, sources, steam
from .util import human_size, setup_logging


def _parse_set(values: list[str] | None) -> dict[str, str]:
    result: dict[str, str] = {}
    for item in values or []:
        if "=" not in item:
            raise SystemExit(f"--set expects key=value, got: {item}")
        key, _, value = item.partition("=")
        result[key.strip()] = value
    return result


def cmd_scan_games(_args: argparse.Namespace) -> int:
    games = steam.scan_steam_games()
    print(f"Steam root: {steam.steam_root()}")
    print(f"Libraries : {', '.join(str(p) for p in steam.library_folders())}")
    print(f"Games     : {len(games)}")
    for game in games:
        if not game.exists:
            continue
        info = steam.describe_game(game.install_dir)
        status = installer.inspect(game.install_dir)
        state = f"{status.kind} {status.version}" if status.patched else "clean"
        print(
            f"  {game.appid:>8}  {game.name[:40]:<42} {info['direct3d']:<16} "
            f"{info['arch'] or '-':<5} {state}"
        )
    return 0


def cmd_versions(args: argparse.Namespace) -> int:
    releases = (
        sources.fetch_dxvk_releases() if args.kind == "dxvk" else sources.fetch_gplasync_releases()
    )
    for release in releases[: args.limit or len(releases)]:
        mark = "*" if sources.is_installed(release.kind, release.version) else " "
        print(f" {mark} {release.version:<14} {release.date or '-':<12} {human_size(release.size)}")
    print(f"total: {len(releases)}")
    return 0


def cmd_download(args: argparse.Namespace) -> int:
    releases = (
        sources.fetch_dxvk_releases() if args.kind == "dxvk" else sources.fetch_gplasync_releases()
    )
    match = next((r for r in releases if r.version == args.download), None)
    if match is None:
        match = next(
            (r for r in releases if r.version.lstrip("v") == args.download.lstrip("v")), None
        )
    if match is None:
        print(f"version not found: {args.download}", file=sys.stderr)
        return 1

    def progress(done: int, total: int) -> None:
        percent = f"{done * 100 / total:.0f}%" if total else human_size(done)
        print(f"\r  downloading {percent}", end="", flush=True)

    path = sources.download_release(match, progress=progress)
    print(f"\n  extracted to {path}")
    return 0


def cmd_install(args: argparse.Namespace) -> int:
    exit_code = 0
    for raw in args.game or []:
        game_dir = Path(raw).expanduser()
        result = installer.install(
            game_dir,
            args.kind,
            args.install,
            arch=args.arch or "",
            d3d_hint=args.d3d or steam.guess_direct3d(game_dir),
            force_backup=args.force_backup,
        )
        print(result.message)
        if result.warning:
            print(f"warning: {result.warning}")
        if not result.success:
            exit_code = 1
    return exit_code


def cmd_restore(args: argparse.Namespace) -> int:
    result = installer.restore(Path(args.game).expanduser())
    print(result.message)
    return 0 if result.success else 1


def cmd_status(args: argparse.Namespace) -> int:
    for raw in args.game or []:
        game_dir = Path(raw).expanduser()
        status = installer.inspect(game_dir)
        print(f"{game_dir}")
        print(f"  patched : {status.patched} {status.kind} {status.version}".rstrip())
        print(f"  dll dir : {status.dll_dir or game_dir}")
        print(f"  backups : {', '.join(status.backup_files) or '-'}")
        print(f"  dxvk    : {', '.join(status.dxvk_files) or '-'}")
        print(f"  conf    : {status.conf_present}")
    return 0


def cmd_fingerprint(args: argparse.Namespace) -> int:
    exit_code = 0
    for raw in args.game or []:
        game_dir = Path(raw).expanduser()
        fp = fingerprint.fingerprint_game(game_dir)
        print(f"{game_dir}")
        verdict = "official" if fp.official else ("unverifiable" if fp.unverifiable else "clean")
        managed = "managed" if fp.managed else "NOT managed by this tool"
        print(f"  dll dir  : {fp.dll_dir or game_dir}")
        print(f"  dxvk     : {fp.version or '?'} [{fp.arch or '?'}] {verdict} ({managed})")
        for dll in fp.dlls:
            if not dll.present:
                continue
            state = f"dxvk v{dll.embedded_version}" if dll.is_dxvk else "not dxvk"
            match = f" = {dll.matched}" if dll.matched else " (no cache match)"
            print(f"  {dll.name:15} {state:14} {dll.arch:3} {dll.sha256[:16]}{match}")
    return exit_code


def cmd_adopt(args: argparse.Namespace) -> int:
    exit_code = 0
    for raw in args.game or []:
        game_dir = Path(raw).expanduser()
        message, backed = fingerprint.adopt(game_dir, backup_from_system_dirs=args.backup_system)
        print(message)
        if backed:
            print(f"  system restore points: {', '.join(backed)}")
        if "not found" in message or "No DXVK" in message:
            exit_code = 1
    return exit_code


def cmd_gen_conf(args: argparse.Namespace) -> int:
    try:
        model = confspec.load_model(Path(args.reference) if args.reference else None)
        if model.option_count == 0:
            print("no reference file found; pass --reference path/to/dxvk.conf", file=sys.stderr)
            return 1
        values = _parse_set(args.set)
        unknown = [key for key in values if key not in {g.key for g in model.groups}]
        if unknown:
            print(f"warning: unknown option(s): {', '.join(unknown)}", file=sys.stderr)
        text = confbuild.build_conf(model.groups, values, section_order=model.section_order)
        if args.output:
            target = Path(args.output).expanduser()
            target.parent.mkdir(parents=True, exist_ok=True)
            tmp = target.with_name(
                f"{target.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
            )
            try:
                with tmp.open("w", encoding="utf-8", newline="\r\n") as fh:
                    fh.write(text)
                os.replace(tmp, target)
            except OSError as exc:
                print(f"could not write {target}: {exc}", file=sys.stderr)
                try:
                    tmp.unlink()
                except OSError:
                    pass
                return 1
            print(f"wrote {target} ({confbuild.count_lines(text)} option lines)")
        else:
            print(text, end="")
    except (confspec.ValidationError, OSError) as exc:
        print(f"could not generate dxvk.conf: {exc}", file=sys.stderr)
        return 1
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="dxvk_toolkit", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("-v", "--verbose", action="store_true", help="verbose logging")
    parser.add_argument("--no-gui", action="store_true", help="never start the window")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--scan-games", action="store_true", help="list detected games")
    group.add_argument("--versions", action="store_true", help="list downloadable versions")
    group.add_argument("--download", metavar="VERSION", help="download a version")
    group.add_argument("--install", metavar="VERSION",
                       help="install a cached version into --game")
    group.add_argument("--restore", action="store_true", help="restore backups in --game")
    group.add_argument("--status", action="store_true", help="show the state of --game folders")
    group.add_argument("--fingerprint", action="store_true",
                       help="identify the DXVK DLLs inside --game (version + hash match)")
    group.add_argument("--adopt", action="store_true",
                       help="take over an existing DXVK installation in --game")
    group.add_argument("--gen-conf", action="store_true", help="generate a dxvk.conf")

    parser.add_argument("--kind", choices=("dxvk", "gplasync"), default="dxvk")
    parser.add_argument("--game", action="append", help="game folder (repeatable)")
    parser.add_argument("--arch", choices=("x32", "x64"), default="")
    parser.add_argument("--d3d", default="")
    parser.add_argument("--force-backup", action="store_true")
    parser.add_argument("--backup-system", action="store_true",
                        help="with --adopt: build restore points from the Windows system directories")
    parser.add_argument("--limit", type=int, default=0, help="limit --versions output")
    parser.add_argument("--reference", help="dxvk.conf used by --gen-conf")
    parser.add_argument("--set", action="append", metavar="KEY=VALUE",
                        help="option for --gen-conf (repeatable)")
    parser.add_argument("-o", "--output", help="output file for --gen-conf")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    setup_logging(args.verbose)

    if args.scan_games:
        return cmd_scan_games(args)
    if args.versions:
        return cmd_versions(args)
    if args.install:
        if not args.game:
            parser.error("--install needs --game")
        return cmd_install(args)
    if args.download:
        return cmd_download(args)
    if args.restore:
        if not args.game:
            parser.error("--restore needs --game")
        return cmd_restore(args)
    if args.status:
        if not args.game:
            parser.error("--status needs --game")
        return cmd_status(args)
    if args.fingerprint:
        if not args.game:
            parser.error("--fingerprint needs --game")
        return cmd_fingerprint(args)
    if args.adopt:
        if not args.game:
            parser.error("--adopt needs --game")
        return cmd_adopt(args)
    if args.gen_conf:
        return cmd_gen_conf(args)

    # --no-gui never imports the GUI stack; with no operation there is nothing
    # to do, so print usage and fail rather than starting a window.
    if args.no_gui:
        parser.print_help()
        return 2

    from .ui.app_qml import run as run_qml

    return run_qml()


if __name__ == "__main__":
    raise SystemExit(main())
