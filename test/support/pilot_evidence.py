"""Bounded, redacted observations that survive loss of a pilot subprocess."""

import json
import os
import time


STEPS = {"server/discover", "tools/list", "list_sources", "search_jobs", "get_job"}
OUTCOMES = {
    "ok", "rate_limited", "access_denied", "timeout", "http_error", "network_error",
    "not_found", "gone", "size_limit", "invalid_response", "helper_unavailable",
    "unavailable", "unsupported_session", "rpc_error", "tool_error",
}
MAX_LINE = 1_024
MAX_EVENTS = 48


class PilotEvidence:
    def __init__(self, path):
        self.path = path
        self.fd = None
        self.events = 0
        self.started = time.monotonic()
        self.line = b""
        self.oversize = False
        self.counts = {}

    def __enter__(self):
        self.fd = os.open(self.path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        try:
            parent = os.open(os.path.dirname(os.path.abspath(self.path)), os.O_RDONLY)
            try:
                os.fsync(parent)
            finally:
                os.close(parent)
            self.record("probe_started")
        except BaseException:
            os.close(self.fd)
            self.fd = None
            raise
        return self

    def __exit__(self, *_):
        os.close(self.fd)
        self.fd = None

    def record(self, event, **fields):
        if self.events >= MAX_EVENTS:
            return
        elapsed = int((time.monotonic() - self.started) * 1000)
        data = (json.dumps({"event": event, "elapsed_ms": elapsed, **fields}, separators=(",", ":")) + "\n").encode()
        if os.write(self.fd, data) != len(data):
            raise OSError("short write")
        os.fsync(self.fd)
        self.events += 1

    def ingest(self, data):
        # Drop whole oversized lines, including fragments received in later reads.
        parts = data.split(b"\n")
        for index, part in enumerate(parts):
            if not self.oversize:
                if len(self.line) + len(part) > MAX_LINE:
                    self.line = b""
                    self.oversize = True
                else:
                    self.line += part
            if index != len(parts) - 1:
                if not self.oversize:
                    self.request_line(self.line)
                self.line = b""
                self.oversize = False

    def request_line(self, line):
        try:
            entry = json.loads(line)
        except (ValueError, UnicodeError, RecursionError):
            return
        if not isinstance(entry, dict) or entry.get("event") != "vagas_request":
            return
        if (entry.get("provider"), entry.get("board")) != ("gupy", "candidates"):
            return
        kind, stage = entry.get("kind"), entry.get("stage")
        if kind not in ("initialize", "initialized", "listing") or stage not in ("attempted", "finished"):
            return
        outcome = entry.get("outcome")
        if stage == "finished" and (not isinstance(outcome, str) or outcome not in OUTCOMES):
            return
        # Three known stages, with at most one attempt and one outcome each.
        # Never persist arbitrary stderr, error messages, URLs or payloads.
        key = f"gupy:candidates:{kind}"
        metrics = self.counts.setdefault(key, {"attempted": 0, "finished": 0, "outcomes": {}})
        if metrics[stage] or (stage == "finished" and not metrics["attempted"]):
            return
        self.record(
            "upstream_request", provider="gupy", board="candidates", kind=kind,
            stage=stage, **({"outcome": outcome} if stage == "finished" else {}),
        )
        metrics[stage] += 1
        if stage == "finished":
            metrics["outcomes"][outcome] = 1
