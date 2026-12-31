"""Thread pools, the busy indicator and in-flight task bookkeeping.

Every long operation in the UI goes through here: the pools keep slow work
(cover downloads, detection) away from the interface thread, the busy counter
keeps the spinner on until the *last* running task ends, and the pending sets
collapse duplicate requests for the same object.
"""

from __future__ import annotations

import threading
import time
from collections.abc import Callable
from concurrent.futures import Future, ThreadPoolExecutor
from typing import Any


class JobService:
    """Shared worker-thread infrastructure for the bridge services."""

    def __init__(self, on_busy: Callable[[bool], None]) -> None:
        self._on_busy = on_busy
        # Two pools: identification must not queue behind cover downloads.
        self.pool = ThreadPoolExecutor(max_workers=4, thread_name_prefix="qml-worker")
        self.detect_pool = ThreadPoolExecutor(max_workers=2, thread_name_prefix="qml-detect")
        # Name lookups hit the Steam store: keep them off the detection pool so
        # a slow network never delays the library scan.
        self.name_pool = ThreadPoolExecutor(max_workers=2, thread_name_prefix="qml-names")
        self._lock = threading.Lock()
        # Concurrent operations: the spinner must stay on until the last one
        # ends (a fast detect used to switch it off during a long download).
        self._busy_count = 0
        self._busy = False
        # In-flight task keys, grouped by purpose ("detect", "cover").
        self._pending: dict[str, set[str]] = {}
        # Shared cancellation token: shutdown sets it so running downloads and
        # name lookups stop cooperatively instead of hanging the process exit.
        self.cancel = threading.Event()
        self._active = 0

    # -- busy indicator --------------------------------------------------
    @property
    def busy(self) -> bool:
        return self._busy

    def set_busy(self, value: bool) -> None:
        """Track concurrent work; hide the indicator when the last task ends.

        A plain boolean let a fast task switch the spinner off while a long
        download was still running.
        """
        with self._lock:
            self._busy_count = max(0, self._busy_count + (1 if value else -1))
            busy = self._busy_count > 0
            changed = busy != self._busy
            self._busy = busy
        if changed:
            self._on_busy(busy)

    # -- in-flight bookkeeping -------------------------------------------
    def claim(self, group: str, key: str) -> bool:
        """Reserve ``key``; False when the same key is already in flight."""
        with self._lock:
            bucket = self._pending.setdefault(group, set())
            if key in bucket:
                return False
            bucket.add(key)
            return True

    def release(self, group: str, key: str) -> None:
        with self._lock:
            bucket = self._pending.get(group)
            if bucket is not None:
                bucket.discard(key)

    def pending(self, group: str) -> set[str]:
        with self._lock:
            return set(self._pending.get(group, ()))

    # -- submission -------------------------------------------------------
    def submit(self, pool: ThreadPoolExecutor, fn: Callable[[], Any]) -> Future[Any] | None:
        """Run ``fn`` unless shutdown already started; track active tasks.

        The active count is released through ``add_done_callback`` instead of
        a wrapper around ``fn``: a queued future cancelled by
        ``shutdown(cancel_futures=True)`` never runs its body, so a
        body-scoped decrement would leak and make shutdown drain its whole
        timeout. Done callbacks fire exactly once for every terminal state -
        finished, raised or cancelled.
        """
        with self._lock:
            if self.cancel.is_set():
                return None
            self._active += 1

        def release(_future: Future[Any]) -> None:
            with self._lock:
                self._active -= 1

        try:
            future = pool.submit(fn)
        except BaseException:
            # The task never entered the pool, so no callback will fire.
            with self._lock:
                self._active -= 1
            raise
        future.add_done_callback(release)
        return future

    # -- shutdown --------------------------------------------------------
    def shutdown(self, timeout: float = 5.0) -> None:
        """Signal cancellation, then drain running tasks within ``timeout``."""
        self.cancel.set()
        pools = (self.name_pool, self.detect_pool, self.pool)
        for pool in pools:
            pool.shutdown(wait=False, cancel_futures=True)
        deadline = time.monotonic() + timeout
        while self._active > 0 and time.monotonic() < deadline:
            time.sleep(0.02)
        # With cooperative cancellation in place, wait=True now returns
        # promptly and leaves no live worker threads behind.
        for pool in pools:
            pool.shutdown(wait=True, cancel_futures=True)
