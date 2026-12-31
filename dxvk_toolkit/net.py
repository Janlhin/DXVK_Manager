"""Resilient HTTP helpers built on the standard library.

The application must work on machines behind flaky links or a local proxy, so
every request is attempted with urllib first (direct, then through a proxy) and
finally falls back to the curl binary that ships with Windows 10+.
"""

from __future__ import annotations

import base64
import json
import os
import shutil
import subprocess
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from collections.abc import Callable
from pathlib import Path
from typing import Any

from .paths import settings
from .util import log

USER_AGENT = "DXVK-Version-Manager-Py/1.0 (+https://github.com/artmakh/dxvk-version-mananger)"

DEFAULT_TIMEOUT = 30.0
DEFAULT_RETRIES = 3

# Console-less (PyInstaller windowed) builds must not flash console windows:
# spawning a console binary like curl.exe would otherwise create a visible
# console for every call. CREATE_NO_WINDOW is Windows-only; 0 elsewhere.
_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)


class NetworkError(RuntimeError):
    """Raised when every transport failed for a URL."""


class Cancelled(RuntimeError):
    """Raised when the user cancelled an in-flight operation."""


def _validate_url(url: str) -> str:
    """Only http/https URLs with a host may reach any transport."""
    parsed = urllib.parse.urlsplit(str(url or ""))
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        raise NetworkError(f"unsupported URL: {url}")
    return str(url)


def _unique_staging(target: Path) -> Path:
    """Collision-free staging name for concurrent downloads of the same file."""
    return target.with_name(
        f"{target.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.part"
    )


def system_proxy() -> str:
    """Read the WinINET proxy (the one the Windows settings dialog writes)."""
    if os.name != "nt":
        for key in ("HTTPS_PROXY", "https_proxy", "HTTP_PROXY", "http_proxy"):
            if os.environ.get(key):
                return os.environ[key]
        return ""
    try:
        import winreg  # noqa: WPS433 - Windows only

        with winreg.OpenKey(
            winreg.HKEY_CURRENT_USER,
            r"Software\Microsoft\Windows\CurrentVersion\Internet Settings",
        ) as key:
            enabled, _ = winreg.QueryValueEx(key, "ProxyEnable")
            if not enabled:
                return ""
            server, _ = winreg.QueryValueEx(key, "ProxyServer")
            server = str(server or "").strip()
    except (OSError, ImportError, ValueError):
        return ""
    if not server:
        return ""
    if "=" in server:
        # e.g. "http=127.0.0.1:7897;https=127.0.0.1:7897"
        parts = dict(
            chunk.split("=", 1) for chunk in server.split(";") if "=" in chunk
        )
        server = parts.get("https") or parts.get("http") or ""
    server = server.strip()
    if not server:
        return ""
    return server if "://" in server else "http://" + server


def _proxy_candidates(force_proxy: str | None = None) -> list[str | None]:
    """Ordered list of proxies to try for the current settings."""
    if force_proxy is not None:
        return [force_proxy or None]
    mode = str(settings.get("proxy_mode") or "auto")
    custom = str(settings.get("proxy_url") or "").strip()
    if mode == "direct":
        return [None]
    if mode == "custom":
        # Never silently fall back to a direct connection: that would leak the
        # user's IP/traffic when the configured proxy is unreachable.
        return [custom] if custom else []
    discovered = system_proxy()
    if discovered:
        return [None, discovered]
    return [None]


def _curl_binary() -> str | None:
    found = shutil.which("curl") or shutil.which("curl.exe")
    if found:
        return found
    fallback = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "curl.exe"
    return str(fallback) if fallback.exists() else None


def _opener():
    # Empty ProxyHandler disables environment proxies; an explicit proxy is
    # attached to the Request itself so NO_PROXY cannot silently bypass it.
    return urllib.request.build_opener(urllib.request.ProxyHandler({}))


def _apply_proxy(request: urllib.request.Request, proxy: str | None) -> None:
    if not proxy:
        return
    parsed = urllib.parse.urlsplit(proxy)
    netloc = parsed.netloc
    hostport = netloc.rsplit("@", 1)[-1]
    if not hostport:
        raise NetworkError(f"invalid proxy URL: {proxy}")
    if "@" in netloc:
        userinfo = netloc.rsplit("@", 1)[0]
        creds = base64.b64encode(urllib.parse.unquote(userinfo).encode("utf-8")).decode("ascii")
        request.add_header("Proxy-authorization", "Basic " + creds)
    request.set_proxy(hostport, parsed.scheme.lower() or "http")


def _urllib_get(url: str, proxy: str | None, timeout: float, headers: dict[str, str]) -> bytes:
    request = urllib.request.Request(url, headers={**headers, "User-Agent": USER_AGENT})
    _apply_proxy(request, proxy)
    with _opener().open(request, timeout=timeout) as response:
        return response.read()


def _curl_get(url: str, proxy: str | None, timeout: float, headers: dict[str, str]) -> bytes:
    _validate_url(url)
    binary = _curl_binary()
    if not binary:
        raise NetworkError("curl is not available")
    command = [
        binary,
        "-sS",
        "-L",
        "--fail",
        "--max-time",
        str(int(max(10, timeout))),
        "-A",
        USER_AGENT,
    ]
    for name, value in headers.items():
        command += ["-H", f"{name}: {value}"]
    if proxy:
        command += ["--proxy", proxy, "--noproxy", ""]
    # "--" separates options from the URL so a leading "-" cannot be parsed
    # as a curl option (e.g. "-K file" reading a local config).
    completed = subprocess.run(command + ["--", url], check=False, capture_output=True,
                               creationflags=_NO_WINDOW)
    if completed.returncode != 0:
        raise NetworkError(
            f"curl failed with code {completed.returncode}: "
            f"{completed.stderr.decode('utf-8', 'replace').strip()[:200]}"
        )
    return completed.stdout


def offline() -> bool:
    """True when the user asked the application to stay off the network."""
    return bool(settings.get("offline_mode"))


def _refuse_offline(url: str) -> None:
    if offline():
        raise NetworkError(f"离线模式已开启，已阻止请求：{url}")


def http_get(
    url: str,
    *,
    timeout: float = DEFAULT_TIMEOUT,
    retries: int = DEFAULT_RETRIES,
    headers: dict[str, str] | None = None,
    force_proxy: str | None = None,
) -> bytes:
    """GET a URL and return the raw body, trying every transport in turn."""
    _validate_url(url)
    _refuse_offline(url)
    extra_headers = dict(headers or {})
    last_error: Exception | None = None
    proxies = _proxy_candidates(force_proxy)

    for attempt in range(max(1, retries)):
        for proxy in proxies:
            try:
                return _urllib_get(url, proxy, timeout, extra_headers)
            except Exception as exc:  # noqa: BLE001 - transport errors vary wildly
                last_error = exc
                log.debug("urllib GET failed (%s, proxy=%s): %s", url, proxy, exc)
        for proxy in proxies:
            try:
                return _curl_get(url, proxy, timeout, extra_headers)
            except Exception as exc:  # noqa: BLE001
                last_error = exc
                log.debug("curl GET failed (%s, proxy=%s): %s", url, proxy, exc)
        if attempt + 1 < retries:
            time.sleep(0.6 * (attempt + 1))
    raise NetworkError(f"GET {url} failed: {last_error}")


def get_json(
    url: str,
    *,
    timeout: float = DEFAULT_TIMEOUT,
    retries: int = DEFAULT_RETRIES,
    headers: dict[str, str] | None = None,
) -> Any:
    merged = {"Accept": "application/json", **(headers or {})}
    body = http_get(url, timeout=timeout, retries=retries, headers=merged)
    return json.loads(body.decode("utf-8", "replace"))


def _curl_download(
    url: str,
    destination: Path,
    proxy: str | None,
    timeout: float,
    progress: Callable[[int, int], None] | None,
    cancel: threading.Event | None,
) -> int:
    _validate_url(url)
    binary = _curl_binary()
    if not binary:
        raise NetworkError("curl is not available")
    command = [
        binary,
        "-sS",
        "-L",
        "--fail",
        "--max-time",
        str(int(max(30, timeout))),
        "-A",
        USER_AGENT,
        "-o",
        str(destination),
        "-w",
        "%{size_download}",
    ]
    if proxy:
        command += ["--proxy", proxy, "--noproxy", ""]
    # "--" keeps the URL from ever being interpreted as a curl option.
    command += ["--", url]
    process = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        creationflags=_NO_WINDOW,
    )
    total = 0
    error: BaseException | None = None
    stdout = b""
    stderr = b""
    try:
        while process.poll() is None:
            if cancel is not None and cancel.is_set():
                process.kill()
                raise Cancelled("download cancelled")
            try:
                size = destination.stat().st_size if destination.exists() else 0
            except OSError:
                size = 0
            if progress and size != total:
                total = size
                progress(size, 0)
            time.sleep(0.3)
        stderr = process.stderr.read() if process.stderr else b""
        stdout = process.stdout.read() if process.stdout else b""
        if process.returncode != 0:
            raise NetworkError(
                f"curl download failed: {stderr.decode('utf-8', 'replace').strip()[:200]}"
            )
    except BaseException as exc:  # noqa: BLE001 - always reap the child process
        error = exc
    finally:
        # Reap the child and close both pipes even on cancellation/failure.
        try:
            process.wait()
        except OSError:
            pass
        for pipe in (process.stdout, process.stderr):
            if pipe is not None:
                try:
                    pipe.close()
                except OSError:
                    pass
    if error is not None:
        raise error
    try:
        size = destination.stat().st_size if destination.exists() else 0
    except OSError:
        size = 0
    try:
        reported = int(stdout.decode("ascii", "replace").strip())
    except ValueError:
        reported = -1
    if reported >= 0 and size != reported:
        raise NetworkError(f"curl download incomplete: wrote {size} of {reported} bytes")
    return size


def http_download(
    url: str,
    destination: str | os.PathLike[str],
    *,
    timeout: float = 60.0,
    progress: Callable[[int, int], None] | None = None,
    cancel: threading.Event | None = None,
    force_proxy: str | None = None,
) -> int:
    """Stream a URL to a file. Returns the number of bytes written.

    progress receives (downloaded_bytes, total_bytes); total is 0 when the
    server does not report a content length. Raises Cancelled when the cancel
    event is set, and NetworkError when no transport worked.

    The body is assembled under a unique staging name
    (``<name>.<pid>.<random>.part``, collision-free for concurrent
    downloads of the same file) and renamed only after the transfer
    completes, so a dropped connection cannot leave a truncated file
    under the real name (a half-written cover or archive used to look valid to
    the next run).
    """
    _validate_url(url)
    _refuse_offline(url)
    target = Path(destination)
    target.parent.mkdir(parents=True, exist_ok=True)
    staging = _unique_staging(target)
    proxies = _proxy_candidates(force_proxy)
    last_error: Exception | None = None

    try:
        for proxy in proxies:
            try:
                request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
                _apply_proxy(request, proxy)
                with _opener().open(request, timeout=timeout) as response:
                    try:
                        total = int(response.headers.get("Content-Length") or 0)
                    except (TypeError, ValueError):
                        total = 0
                    written = 0
                    with staging.open("wb") as fh:
                        while True:
                            if cancel is not None and cancel.is_set():
                                raise Cancelled("download cancelled")
                            chunk = response.read(262144)
                            if not chunk:
                                break
                            fh.write(chunk)
                            written += len(chunk)
                            if progress:
                                progress(written, total)
                    # HTTPResponse._safe_read can swallow IncompleteRead; a
                    # short body must never be committed as a complete file.
                    if total > 0 and written != total:
                        raise NetworkError(
                            f"truncated download: received {written} of {total} bytes"
                        )
                    os.replace(staging, target)
                    return written
            except Cancelled:
                raise
            except Exception as exc:  # noqa: BLE001
                last_error = exc
                log.debug("urllib download failed (%s, proxy=%s): %s", url, proxy, exc)

        for proxy in proxies:
            try:
                written = _curl_download(url, staging, proxy, timeout, progress, cancel)
                os.replace(staging, target)
                return written
            except Cancelled:
                raise
            except Exception as exc:  # noqa: BLE001
                last_error = exc
                log.debug("curl download failed (%s, proxy=%s): %s", url, proxy, exc)

        raise NetworkError(f"download {url} failed: {last_error}")
    except BaseException:
        try:
            staging.unlink()
        except OSError:
            pass
        raise


def check_connectivity(timeout: float = 8.0) -> bool:
    try:
        http_get("https://api.github.com/rate_limit", timeout=timeout, retries=1)
        return True
    except Exception:  # noqa: BLE001
        return False
