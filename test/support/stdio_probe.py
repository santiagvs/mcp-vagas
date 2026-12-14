"""Independent JSON-RPC smoke test. Uses only Python's standard library."""

import argparse
from contextlib import nullcontext
from datetime import datetime, timedelta
import json
import os
import re
import selectors
import subprocess
import sys
import tempfile
import time
from pilot_evidence import PilotEvidence, STEPS


VERSION = "2026-07-28"
META = {
    "io.modelcontextprotocol/protocolVersion": VERSION,
    "io.modelcontextprotocol/clientCapabilities": {},
}
VTEX_BOARD = (("greenhouse", "vtex"),)
EXPANDED_BOARDS = VTEX_BOARD + (
    ("greenhouse", "quintoandar"),
    ("greenhouse", "wikimedia"),
    ("ashby", "canals"),
)
TARGETED_BOARDS = (
    ("greenhouse", "ebanx"),
    ("greenhouse", "c6bank"),
    ("greenhouse", "inter"),
    ("greenhouse", "arcoeducacao"),
    ("greenhouse", "xpinc"),
) + VTEX_BOARD + (
    ("ashby", "nubank"),
    ("ashby", "alternativepayments"),
)
INTERNATIONAL_BOARDS = (
    ("greenhouse", "sezzle"),
    ("greenhouse", "canonical"),
    ("ashby", "ascertain"),
    ("ashby", "canals"),
    ("ashby", "infisical"),
    ("ashby", "reacher"),
    ("ashby", "savvy"),
    ("ashby", "supabase"),
)
# Trinks is awaiting a separate permission check; do not probe its API.
BRAZIL_CANDIDATE_BOARDS = (
    ("greenhouse", "ebanx"),
    ("greenhouse", "inter"),
    ("greenhouse", "arcoeducacao"),
    ("greenhouse", "xpinc"),
    ("greenhouse", "stone"),
    ("ashby", "nubank"),
    ("ashby", "alternativepayments"),
)
INTERNATIONAL_CANDIDATE_BOARDS = (
    ("greenhouse", "sezzle"),
    ("greenhouse", "canonical"),
    ("ashby", "ascertain"),
    ("ashby", "canals"),
    ("ashby", "infisical"),
    ("ashby", "savvy"),
    ("ashby", "careers.mural"),
    ("ashby", "sardine"),
)
COMMAND = [
    "elixir", "--erl", "-noinput", "-S", "mix", "run", "--no-compile",
    "-e", "VagasMcp.Server.serve()",
]


class ProbeFailure(RuntimeError):
    def __init__(self, reason, rpc_code=None):
        super().__init__(reason)
        self.reason = reason
        self.rpc_code = rpc_code


class Probe:
    def __init__(self, process, timeout, evidence=None, total_timeout=None):
        self.process = process
        self.timeout = timeout
        self.total_deadline = None if total_timeout is None else time.monotonic() + total_timeout
        self.evidence = evidence
        self.pending = b""
        self.request_id = 0
        self.step = None
        if evidence:
            os.set_blocking(process.stderr.fileno(), False)

    def read_evidence(self):
        for _ in range(16):
            if not self.evidence or self.read_stderr() is not True:
                break

    def read_stderr(self):
        try:
            data = os.read(self.process.stderr.fileno(), 8192)
        except BlockingIOError:
            return None
        if data:
            self.evidence.ingest(data)
        return bool(data)

    def request(self, method, **params):
        self.step = params.get("name", method)
        if self.step not in STEPS:
            self.step = "other"
        self.request_id += 1
        message = {
            "jsonrpc": "2.0",
            "id": self.request_id,
            "method": method,
            "params": {**params, "_meta": META},
        }
        deadline = time.monotonic() + self.timeout
        if self.total_deadline is not None:
            deadline = min(deadline, self.total_deadline)
        if deadline <= time.monotonic():
            raise ProbeFailure("pilot_deadline")

        if self.evidence:
            self.evidence.record("local_rpc_started", step=self.step)
        try:
            stream = self.process.stdin
            stream.write(json.dumps(message).encode() + b"\n")
            stream.flush()
        except BrokenPipeError:
            raise ProbeFailure("server_exited") from None

        with selectors.DefaultSelector() as selector:
            selector.register(self.process.stdout, selectors.EVENT_READ)
            if self.evidence:
                selector.register(self.process.stderr, selectors.EVENT_READ)
            while b"\n" not in self.pending:
                remaining = deadline - time.monotonic()
                ready = selector.select(remaining) if remaining > 0 else []
                if not ready:
                    reason = "pilot_deadline" if deadline == self.total_deadline else "client_wait_timeout"
                    raise ProbeFailure(reason)
                for key, _ in ready:
                    if key.fileobj == self.process.stderr:
                        if self.read_stderr() is False:
                            selector.unregister(key.fileobj)
                    else:
                        data = os.read(self.process.stdout.fileno(), 8192)
                        if not data:
                            raise ProbeFailure("server_exited")
                        self.pending += data
                        if len(self.pending) > 64 * 1024:
                            raise ProbeFailure("response_size_limit")

        line, self.pending = self.pending.split(b"\n", 1)
        response = json.loads(line)
        if not isinstance(response, dict) or response.get("jsonrpc") != "2.0" or response.get("id") != self.request_id:
            raise ProbeFailure("invalid_rpc_envelope")
        if self.evidence:
            self.read_evidence()
            self.evidence.record("local_rpc_answered", step=self.step)
        if "error" in response:
            error = response["error"]
            if not isinstance(error, dict):
                raise ProbeFailure("invalid_rpc_envelope")
            reason = {
                "Request execution timed out": "transport_execution_timeout",
                "Request expired in the execution queue": "transport_queue_timeout",
            }.get(error.get("message"), "rpc_error")
            code = error.get("code")
            raise ProbeFailure(reason, code if isinstance(code, int) else None)
        if "result" not in response:
            raise ProbeFailure("invalid_rpc_envelope")
        return response["result"]

    def tool(self, name, **arguments):
        return self.request("tools/call", name=name, arguments=arguments)


def verify(probe):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    assert "tools" in discover["capabilities"]

    tools = probe.request("tools/list")["tools"]
    assert {tool["name"] for tool in tools} == {"search_jobs", "get_job", "list_sources"}
    assert all(tool["annotations"]["readOnlyHint"] for tool in tools)
    get_job = next(tool for tool in tools if tool["name"] == "get_job")
    id_pattern = get_job["inputSchema"]["properties"]["id"]["pattern"]
    assert re.fullmatch(id_pattern, "ashby-careers.mural-a0000000-0000-4000-8000-000000000001")
    assert not re.fullmatch(id_pattern, "ashby-../bad")

    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["mode"] == "simulated" and sources["network_sources_enabled"] is False

    result = probe.tool("search_jobs")["structuredContent"]
    assert result["mode"] == "simulated"
    assert result["window_days"] == 7
    assert [job["id"] for job in result["recent"]] == [
        "elixir-remoto", "fullstack-ja-enviada", "dotnet-curitiba",
    ]
    assert [job["id"] for job in result["undated"]] == ["produto-sem-data"]
    assert [job["id"] for job in result["ambitious"]] == ["backend-senior"]
    assert [(job["id"], job["location_issue"]) for job in result["location_review"]] == [
        ("produto-latam-a-verificar", "remote_region_unverified"),
    ]
    assert result["blocked_by_guard"] == 2
    assert "profile_evidence" not in json.dumps(result)

    details = probe.tool("get_job", id="elixir-remoto")["structuredContent"]
    assert "APIs para um produto B2B em Elixir" in details["description"]
    assert details["requirements"]["required"] != details["requirements"]["preferred"]
    assert "profile_evidence" not in json.dumps(details)

    rejected = probe.tool("get_job", id="guard-bloqueou")
    assert rejected["isError"] is True
    assert "FIXTURE_GUARD" not in json.dumps(rejected)
    assert probe.tool("get_job", id="guard-indisponivel")["isError"] is True
    assert probe.tool("get_job", id="../invalid")["isError"] is True
    assert probe.tool("search_jobs", limit=0)["isError"] is True
    assert probe.tool("search_jobs", path="profile.json")["isError"] is True
    assert probe.tool("search_jobs", window_days=8)["isError"] is True
    assert probe.tool("search_jobs", window_days="30")["isError"] is True
    assert probe.tool("search_jobs", window_days=14)["structuredContent"]["window_days"] == 14
    extended = probe.tool("search_jobs", window_days=30)["structuredContent"]
    assert extended["window_days"] == 30
    assert "dotnet-antiga" in [job["id"] for job in extended["recent"]]
    assert [job["id"] for job in extended["undated"]] == ["produto-sem-data"]
    founding = probe.tool("search_jobs", founding_only=True)["structuredContent"]
    assert all(not founding[bucket] for bucket in ("recent", "undated", "ambitious", "location_review"))

    return {
        "protocol": VERSION,
        "mode": result["mode"],
        "tools": sorted(tool["name"] for tool in tools),
        "recent": [job["id"] for job in result["recent"]],
        "undated": [job["id"] for job in result["undated"]],
        "ambitious": [job["id"] for job in result["ambitious"]],
        "location_review": [job["id"] for job in result["location_review"]],
        "blocked_by_guard": result["blocked_by_guard"],
    }


def verify_missing_guard(probe, expected):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["mode"] == "live"
    assert sources["network_sources_enabled"] is False
    assert sources["guard"] == "unavailable"
    assert tuple((source["id"], source["board"]) for source in sources["sources"]) == expected
    assert probe.tool("search_jobs")["isError"] is True
    assert probe.tool("get_job", id="gh-vtex-1")["isError"] is True
    return {"protocol": VERSION, "mode": "live", "guard": "unavailable", "boards": expected}


def verify_deadline(probe):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    result = probe.tool("search_jobs")["structuredContent"]
    assert result["coverage_partial"] and not result["truncated"]
    ready, interrupted = result["sources"]
    assert ready["status"] == "listed" and ready["rows_received"] == 0
    assert interrupted["status"] == "refresh_timeout"
    assert interrupted["requests_this_call"]["listing"]["finished"] == 0
    assert result["diagnostics"]["requests_attempted_this_call"] == 2
    return {"mode": "fixture", "coverage_partial": True, "attempted": 2}


def verify_native_fixture(probe):
    assert VERSION in probe.request("server/discover")["supportedVersions"]
    assert {item["name"] for item in probe.request("tools/list")["tools"]} == {
        "get_job", "list_sources", "search_jobs",
    }
    assert probe.tool("list_sources")["structuredContent"]["guard"] == "native"
    response = probe.tool("search_jobs", role="backend")
    data = response["structuredContent"]
    assert data["blocked_by_guard"] == 2 and data["history_checked"] is False
    assert {job["id"] for job in data["recent"]} == {
        "gh-vtex-1", "ashby-nubank-a0000000-0000-4000-8000-000000000001",
    }
    assert "FIXTURE_PRIVATE_MARKER" not in json.dumps(response)
    assert probe.tool("get_job", id="gh-vtex-1")["structuredContent"]["description"] is None
    for job_id in ("gh-vtex-2", "gh-vtex-3"):
        assert probe.tool("get_job", id=job_id)["isError"] is True
    return {"protocol": VERSION, "guard": "native", "allowed": 2, "blocked": 2}


def verify_native_startup(probe):
    assert VERSION in probe.request("server/discover")["supportedVersions"]
    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["guard"] == "native" and sources["network_sources_enabled"] is True
    # Discovery and source status are read-only here. Only the injected
    # fixture, not this actual startup path, receives a search call.


def verify_gupy(probe, fixture=False):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    tools = probe.request("tools/list")["tools"]
    assert {tool["name"] for tool in tools} == {"search_jobs", "get_job", "list_sources"}
    source_info = probe.tool("list_sources")["structuredContent"]
    assert source_info["guard"] == "canonical" and source_info["network_sources_enabled"]
    assert [(s["id"], s["board"]) for s in source_info["sources"]] == [("gupy", "candidates")]

    reply = probe.tool("search_jobs", role="backend", limit=3)
    if reply.get("isError"):
        raise ProbeFailure("search_tool_error")
    result = reply["structuredContent"]
    assert result["recent"] == [] and result["history_checked"] is False
    source, = result["sources"]
    assert source["id"] == "gupy" and source["board"] == "candidates"
    attempts = source["requests_this_call"]
    assert result["diagnostics"]["requests_attempted_this_call"] <= 3
    assert attempts["listing"]["attempted"] <= 1 and attempts["detail"]["attempted"] == 0
    buckets = ("recent", "undated", "ambitious", "location_review")
    visible = [job for bucket in buckets for job in result[bucket]]
    assert all(job["publication"]["date"] is None for job in visible)
    assert all(job["availability"]["status"] == "unconfirmed" for job in visible)

    if visible:
        detail = probe.tool("get_job", id=visible[0]["id"])["structuredContent"]
        assert detail["description"] is None
        assert detail["requirements"]["required"] == detail["requirements"]["preferred"] == []

    if fixture:
        assert source["status"] == "listed" and len(result["undated"]) == 1
        assert result["diagnostics"]["requests_attempted_this_call"] == 3
        assert result["diagnostics"]["invalid_fields"] == 1
        assert source["invalid_fields_by_reason"] == {"job_url_id_mismatch": 1, "missing_company": 1}
        assert not source["all_rows_invalid"]
        encoded = json.dumps(result, ensure_ascii=False)
        assert "Descrição sintética" not in encoded and "nao-registre" not in encoded
        assert "Descrição sintética" not in json.dumps(detail, ensure_ascii=False)
        warm = probe.tool("search_jobs", role="full_stack")["structuredContent"]
        assert warm["diagnostics"]["requests_attempted_this_call"] == 0

    return {
        "protocol": VERSION,
        "mode": "fixture" if fixture else "live",
        "provider": "gupy",
        **{bucket: len(result[bucket]) for bucket in buckets},
        "source": source,
        "get_job_checked": bool(visible),
        "coverage_partial": result["coverage_partial"],
        "diagnostics": result["diagnostics"],
    }


def verify_live(probe, expected):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["mode"] == "live" and sources["network_sources_enabled"]
    assert sources["guard"] == "canonical"
    assert tuple((source["id"], source["board"]) for source in sources["sources"]) == expected

    reply = probe.tool("search_jobs", limit=20)
    if reply.get("isError"):
        raise ProbeFailure("search_tool_error")
    result = reply["structuredContent"]
    assert result["mode"] == "live" and result["history_checked"] is False
    assert tuple((source["id"], source["board"]) for source in result["sources"]) == expected
    now = datetime.fromisoformat(result["reference_time"])
    buckets = ("recent", "undated", "ambitious", "location_review")
    jobs = [job for bucket in buckets for job in result[bucket]]
    for job in jobs:
        if job["publication"]["date"] is None:
            continue
        date = datetime.fromisoformat(job["publication"]["date"])
        assert timedelta(0) <= now - date <= timedelta(days=7)
        basis = {"greenhouse": "original_first", "ashby": "original_last"}
        assert job["publication"]["basis"] == basis[job["source"]]
    assert all(job["publication"]["date"] is None for job in result["undated"])

    assert len({job["id"] for job in jobs}) == len(jobs)
    by_board = {}
    location_evidence = {bucket: {} for bucket in buckets}
    review_reasons = {}
    curitiba_by_modality = {}
    for bucket in buckets:
        for job in result[bucket]:
            board = job["id"].split("-", 2)[1]
            counts = by_board.setdefault(board, dict.fromkeys(buckets, 0))
            counts[bucket] += 1
            remote = job["modality"] == "remote" and job["brazil_eligibility"] == "eligible"
            curitiba = (
                (
                    "curitiba" in job["location"].casefold()
                    or (job["location_claims"] or {}).get("body_city") == "Curitiba"
                )
                and job["modality"] in ("hybrid", "onsite")
            )
            category = "remote_br_signal" if remote else "local_curitiba" if curitiba else "review"
            counts = location_evidence[bucket]
            counts[category] = counts.get(category, 0) + 1
            if bucket == "location_review":
                issue = job["location_issue"]
                assert issue
                review_reasons[issue] = review_reasons.get(issue, 0) + 1
            else:
                assert job["location_issue"] is None and (remote or curitiba)
            if "curitiba" in job["location"].casefold():
                mode = job["modality"]
                curitiba_by_modality[mode] = curitiba_by_modality.get(mode, 0) + 1

    details_checked = []
    for provider in ("greenhouse", "ashby"):
        job = next((item for item in jobs if item["source"] == provider), None)
        if job:
            details = probe.tool("get_job", id=job["id"])["structuredContent"]
            assert details["id"] == job["id"] and details["mode"] == "live"
            assert details["description"] is None
            assert set(details["requirements"]) == {"required", "preferred", "ambiguous"}
            details_checked.append(provider)

    return {
        "protocol": VERSION,
        "mode": "live",
        "sources": result["sources"],
        "recent": len(result["recent"]),
        "undated": len(result["undated"]),
        "ambitious": len(result["ambitious"]),
        "location_review": len(result["location_review"]),
        "location_review_reasons": review_reasons,
        "results_by_board": by_board,
        "location_evidence": location_evidence,
        "curitiba_by_modality": curitiba_by_modality,
        "truncated": result["truncated"],
        "coverage_partial": result["coverage_partial"],
        "blocked_by_guard": result["blocked_by_guard"],
        "details_limited": result["details_limited"],
        "source_paused": result["source_paused"],
        "get_job_checked": details_checked,
        "diagnostics": result["diagnostics"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--live-no-guard", action="store_true")
    modes.add_argument("--offline-deadline", action="store_true")
    modes.add_argument("--offline-gupy", action="store_true")
    modes.add_argument("--offline-native", metavar="ARTIFACT", help="Native guard fixture; never contacts a board.")
    modes.add_argument("--gupy-pilot", action="store_true", help="One Gupy pilot search, only after separate approval.")
    modes.add_argument("--live", action="store_true", help="Query the real VTEX board once.")
    modes.add_argument("--expanded", action="store_true", help="Query the four proposed boards once.")
    modes.add_argument("--targeted", action="store_true", help="Query the fintech/Curitiba pilot once.")
    modes.add_argument("--international", action="store_true", help="Query the international pilot once.")
    modes.add_argument("--candidate-brazil", action="store_true", help="Query the seven proposed Brazil boards once, with separate approval.")
    modes.add_argument("--candidate-international", action="store_true", help="Query the eight proposed international boards once, with separate approval.")
    parser.add_argument("--evidence-file", help="New private JSONL file on the host for redacted Gupy pilot observations.")
    options = parser.parse_args()
    if options.gupy_pilot and not options.evidence_file:
        parser.error("--gupy-pilot requires --evidence-file in an existing writable host directory")
    if options.evidence_file and not (options.gupy_pilot or options.offline_gupy):
        parser.error("--evidence-file is only for Gupy probes")
    variants = (
        (options.live, VTEX_BOARD),
        (options.expanded, EXPANDED_BOARDS),
        (options.targeted, TARGETED_BOARDS),
        (options.international, INTERNATIONAL_BOARDS),
        (options.candidate_brazil, BRAZIL_CANDIDATE_BOARDS),
        (options.candidate_international, INTERNATIONAL_CANDIDATE_BOARDS),
    )
    boards = next((batch for enabled, batch in variants if enabled), None)
    with tempfile.TemporaryDirectory() as tmp:
        env = {key: val for key, val in os.environ.items() if not key.startswith("VAGAS_")}
        if options.offline_deadline:
            command = COMMAND[:-2] + ["test/support/stdio_deadline_fixture.exs.fixture"]
            print(json.dumps(run(env, verify_deadline, timeout=6, command=command)))
            return
        if options.offline_native:
            artifact = os.path.abspath(options.offline_native)
            if not os.path.isdir(artifact):
                parser.error("--offline-native requires a prepared artifact directory")
            env.update({
                "VAGAS_SOURCE": "boards",
                "VAGAS_GREENHOUSE_BOARDS": "vtex",
                "VAGAS_ASHBY_BOARDS": "nubank",
                "VAGAS_GUARD_BACKEND": "native",
            })
            missing = run(
                env, lambda probe: verify_missing_guard(probe, (("greenhouse", "vtex"), ("ashby", "nubank"))), timeout=6,
            )
            command = [
                "elixir", "--erl", "-noinput",
                "-pa", "_build/dev/lib/vagas_mcp/ebin",
                "-pa", "_build/dev/lib/snodo/ebin",
                "-pa", artifact,
            ]
            run(env, verify_native_startup, timeout=6, command=command + [
                "-e", "{:ok, _} = Application.ensure_all_started(:vagas_mcp); VagasMcp.Server.serve()",
            ])
            result = run(env, verify_native_fixture, timeout=6, command=command + [
                "test/support/stdio_native_fixture.exs.fixture",
            ])
            print(json.dumps({**result, "missing_artifact_blocks": missing["guard"] == "unavailable"}))
            return
        if options.offline_gupy:
            path = os.path.join(tmp, "posting_guard.py")
            env.update({"VAGAS_SOURCE": "gupy", "VAGAS_POSTING_GUARD": path})
            run(env, lambda probe: verify_missing_guard(probe, (("gupy", "candidates"),)), timeout=6)
            for name in ("posting_guard.py", "page_decode.py"):
                with open(os.path.join(tmp, name), "x", encoding="utf-8"):
                    pass
            command = COMMAND[:-2] + ["test/support/stdio_gupy_fixture.exs.fixture"]
            print(json.dumps(run(
                env, lambda probe: verify_gupy(probe, fixture=True), timeout=6, command=command,
                evidence_path=options.evidence_file, total_timeout=10,
            )))
            return
        if options.live_no_guard:
            path = os.path.join(tmp, "posting_guard.py")
            checks = [
                run(
                    {**env, **board_environment(batch, path)},
                    lambda probe, expected=batch: verify_missing_guard(probe, expected),
                    timeout=6,
                )
                for batch in (
                    TARGETED_BOARDS, INTERNATIONAL_BOARDS,
                    BRAZIL_CANDIDATE_BOARDS, INTERNATIONAL_CANDIDATE_BOARDS,
                )
            ]
            print(json.dumps({"mode": "live", "guard": "unavailable", "checks": checks}))
            return
        if boards or options.gupy_pilot:
            path = os.environ.get("VAGAS_POSTING_GUARD")
            if not path or not os.path.isabs(path) or not os.path.isfile(path):
                parser.error("live probes require VAGAS_POSTING_GUARD pointing to the canonical script")
            if options.gupy_pilot:
                env.update({"VAGAS_SOURCE": "gupy", "VAGAS_POSTING_GUARD": path})
                verify_server = verify_gupy
            else:
                env.update(board_environment(boards, path))
                verify_server = lambda probe: verify_live(probe, boards)
        else:
            verify_server = verify
        print(json.dumps(run(
            env, verify_server, timeout=31 if options.gupy_pilot else 55 if boards else 6,
            evidence_path=options.evidence_file, total_timeout=38 if options.gupy_pilot else None,
        ), ensure_ascii=False))


def board_environment(boards, guard_path):
    return {
        "VAGAS_SOURCE": "greenhouse" if boards == VTEX_BOARD else "boards",
        "VAGAS_POSTING_GUARD": guard_path,
        **{
            f"VAGAS_{provider.upper()}_BOARDS": ",".join(
                token for source, token in boards if source == provider
            )
            for provider in ("greenhouse", "ashby")
        },
    }


def request_evidence(stderr, env):
    """Only count trusted-shape events; never print arbitrary stderr."""
    allowed = {
        (provider, board)
        for provider in ("greenhouse", "ashby")
        for board in env.get(f"VAGAS_{provider.upper()}_BOARDS", "").split(",")
        if board
    }
    if env.get("VAGAS_SOURCE") == "gupy":
        allowed = {("gupy", "candidates")}
    counts = {}
    outcomes = {
        "ok", "rate_limited", "access_denied", "timeout", "http_error", "network_error",
        "not_found", "gone", "size_limit", "invalid_response", "helper_unavailable", "unavailable",
        "unsupported_session", "rpc_error", "tool_error",
    }
    stderr.seek(0)
    for line in stderr.read(32_768).splitlines():
        try:
            event = json.loads(line)
        except (ValueError, UnicodeError):
            continue
        if not isinstance(event, dict) or event.get("event") != "vagas_request":
            continue
        provider, board, kind, stage = (
            event.get(field) for field in ("provider", "board", "kind", "stage")
        )
        if not all(isinstance(item, str) for item in (provider, board, kind, stage)):
            continue
        kinds = ("initialize", "initialized", "listing") if provider == "gupy" else ("listing", "detail")
        if (provider, board) not in allowed or kind not in kinds:
            continue
        if stage not in ("attempted", "finished"):
            continue
        metrics = counts.setdefault(
            f"{provider}:{board}:{kind}", {"attempted": 0, "finished": 0, "outcomes": {}},
        )
        metrics[stage] += 1
        outcome = event.get("outcome")
        if stage == "finished" and isinstance(outcome, str) and outcome in outcomes:
            metrics["outcomes"][outcome] = metrics["outcomes"].get(outcome, 0) + 1
    return counts


def run(env, verify_server, timeout, command=COMMAND, evidence_path=None, total_timeout=None):
    if evidence_path is None:
        with tempfile.TemporaryFile() as stderr:
            return run_process(env, verify_server, timeout, command, stderr, None, total_timeout)

    try:
        with PilotEvidence(evidence_path) as evidence:
            return run_process(env, verify_server, timeout, command, subprocess.PIPE, evidence, total_timeout)
    except OSError:
        print(json.dumps({"status": "inconclusive", "reason": "probe_io_error"}), file=sys.stderr)
        raise SystemExit(1) from None


def run_process(env, verify_server, timeout, command, stderr, evidence, total_timeout):
    with subprocess.Popen(
        command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=stderr, env=env,
    ) as process:
        probe = Probe(process, timeout, evidence, total_timeout)
        try:
            outcome = verify_server(probe)
            process.stdin.close()
            if process.wait(timeout=5) != 0:
                raise ProbeFailure("server_exited")
            os.set_blocking(process.stdout.fileno(), False)
            if probe.pending or os.read(process.stdout.fileno(), 1):
                raise ProbeFailure("unexpected_stdout")
            if evidence:
                probe.read_evidence()
                evidence.record("probe_finished", server_returncode=process.returncode)
            return outcome
        except (Exception, KeyboardInterrupt) as error:
            if isinstance(error, ProbeFailure) and error.reason == "server_exited" and process.poll() is None:
                try:
                    process.wait(timeout=0.25)
                except subprocess.TimeoutExpired:
                    pass
            stopped_by_probe = process.poll() is None
            if stopped_by_probe:
                process.kill()
                process.wait(timeout=5)
            if not env.get("VAGAS_SOURCE"):
                raise

            diagnostic = {
                "status": "inconclusive",
                "reason": error.reason if isinstance(error, ProbeFailure) else (
                    "server_shutdown_timeout" if isinstance(error, subprocess.TimeoutExpired) else "probe_failed"
                ),
                "last_local_step": probe.step,
                "server_returncode": process.returncode,
                "stopped_by_probe": stopped_by_probe,
            }
            if isinstance(error, ProbeFailure) and error.rpc_code is not None:
                diagnostic["rpc_code"] = error.rpc_code

            if evidence:
                try:
                    probe.read_evidence()
                    evidence.record("probe_failed", **diagnostic)
                except OSError:
                    diagnostic["evidence_write_failed"] = True
                diagnostic["requests_observed_lower_bound"] = evidence.counts
            else:
                diagnostic["requests_observed_lower_bound"] = request_evidence(stderr, env)
            print(json.dumps(diagnostic), file=sys.stderr)
            raise SystemExit(1) from None


if __name__ == "__main__":
    main()
