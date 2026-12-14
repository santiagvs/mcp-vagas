"""Failure tests for the one-shot Gupy probe; never opens a network socket."""

import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest

from pilot_evidence import PilotEvidence


ROOT = Path(__file__).resolve().parent
SERVER = """
import json, os, signal, sys

json.loads(sys.stdin.readline())
print('raw-text-must-not-persist', file=sys.stderr, flush=True)
for kind, stage, outcome in (
    ('initialize', 'attempted', None),
    ('initialize', 'finished', 'ok'),
    ('listing', 'attempted', None),
):
    print(json.dumps({'event':'vagas_request','provider':'gupy','board':'candidates',
                     'kind':kind,'stage':stage,'outcome':outcome,'body':'sensitive-fixture'}),
          file=sys.stderr, flush=True)
os.kill(os.getpid(), signal.SIGKILL)
"""
DRIVER = """
import os, signal, sys
from pilot_evidence import PilotEvidence
from stdio_probe import run

if sys.argv[2] == 'kill-probe':
    original = PilotEvidence.record
    def record_and_exit(self, event, **fields):
        original(self, event, **fields)
        if event == 'upstream_request' and fields.get('kind') == 'listing':
            os.kill(os.getpid(), signal.SIGKILL)
    PilotEvidence.record = record_and_exit

run({'VAGAS_SOURCE':'gupy'}, lambda probe: probe.tool('search_jobs'), timeout=4,
    command=[sys.executable,'-B','-c',sys.argv[3]], evidence_path=sys.argv[1], total_timeout=5)
"""


class PilotEvidenceTest(unittest.TestCase):
    def run_interrupted(self, mode, path):
        return subprocess.run(
            [sys.executable, "-B", "-c", DRIVER, path, mode, SERVER],
            capture_output=True, cwd=ROOT, timeout=10,
        )

    def evidence_for(self, path):
        text = path.read_text(encoding="utf-8")
        self.assertNotIn("sensitive-fixture", text)
        self.assertNotIn("raw-text-must-not-persist", text)
        self.assertEqual(path.stat().st_mode & 0o777, 0o600)
        return [json.loads(line) for line in text.splitlines()]

    def test_mcp_child_killed_reports_exit_status_and_durable_lower_bound(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "evidence.jsonl"
            process = self.run_interrupted("kill-server", path)
            self.assertEqual(process.returncode, 1, process.stderr)
            failure = json.loads(process.stderr)
            self.assertEqual(failure["server_returncode"], -signal.SIGKILL)
            self.assertFalse(failure["stopped_by_probe"])
            self.assertEqual(failure["last_local_step"], "search_jobs")
            self.assertEqual(failure["requests_observed_lower_bound"]["gupy:candidates:initialize"]["finished"], 1)
            self.assertEqual(failure["requests_observed_lower_bound"]["gupy:candidates:listing"]["finished"], 0)
            self.assertEqual(self.evidence_for(path)[-1]["event"], "probe_failed")

    def test_probe_itself_killed_retains_prior_events_without_claiming_completed_search(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "evidence.jsonl"
            process = self.run_interrupted("kill-probe", path)
            self.assertEqual(process.returncode, -signal.SIGKILL, process.stderr)
            self.assertEqual(process.stdout, b"")
            events = self.evidence_for(path)
            self.assertEqual(events[0]["event"], "probe_started")
            last = events[-1].copy()
            self.assertGreaterEqual(last.pop("elapsed_ms"), 0)
            self.assertEqual(last, {
                "event": "upstream_request", "provider": "gupy", "board": "candidates",
                "kind": "listing", "stage": "attempted",
            })
            self.assertFalse(any(event["event"] in ("probe_failed", "probe_finished") for event in events))

    def test_rejects_oversized_unrecognized_and_duplicate_events_and_never_overwrites(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "evidence.jsonl"
            event = json.dumps({
                "event": "vagas_request", "provider": "gupy", "board": "candidates",
                "kind": "initialize", "stage": "attempted",
            }).encode() + b"\n"
            with PilotEvidence(path) as journal:
                journal.ingest(b"x" * 2_000)
                journal.ingest(event + b'{"provider":"other"}\n' + event[:10])
                journal.ingest(event[10:] + event)
            events = self.evidence_for(path)
            self.assertEqual(len(events), 2)
            self.assertEqual(events[1]["kind"], "initialize")
            with self.assertRaises(FileExistsError):
                with PilotEvidence(path):
                    self.fail("existing evidence was overwritten")

    def test_live_flag_without_a_journal_exits_before_starting_a_server(self):
        result = subprocess.run(
            [sys.executable, "-B", ROOT / "stdio_probe.py", "--gupy-pilot"],
            capture_output=True, timeout=5,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn(b"requires --evidence-file", result.stderr)


if __name__ == "__main__":
    unittest.main()
