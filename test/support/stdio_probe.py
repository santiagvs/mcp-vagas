"""Independent JSON-RPC smoke test. Uses only Python's standard library."""

import argparse
from datetime import datetime, timedelta
import json
import os
import selectors
import subprocess
import sys
import tempfile
import time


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
COMMAND = [
    "elixir", "--erl", "-noinput", "-S", "mix", "run", "--no-compile",
    "-e", "VagasMcp.Server.serve()",
]


class Probe:
    def __init__(self, process, timeout):
        self.process = process
        self.timeout = timeout
        self.pending = b""
        self.request_id = 0

    def request(self, method, **params):
        self.request_id += 1
        message = {
            "jsonrpc": "2.0",
            "id": self.request_id,
            "method": method,
            "params": {**params, "_meta": META},
        }
        stream = self.process.stdin
        stream.write(json.dumps(message).encode() + b"\n")
        stream.flush()

        deadline = time.monotonic() + self.timeout
        with selectors.DefaultSelector() as selector:
            selector.register(self.process.stdout, selectors.EVENT_READ)
            while b"\n" not in self.pending:
                remaining = deadline - time.monotonic()
                if remaining <= 0 or not selector.select(remaining):
                    raise RuntimeError(f"timed out waiting for {method}")
                data = os.read(self.process.stdout.fileno(), 8192)
                if not data:
                    raise RuntimeError(f"server exited while handling {method}")
                self.pending += data
                if len(self.pending) > 64 * 1024:
                    raise RuntimeError("response exceeded probe size limit")

        line, self.pending = self.pending.split(b"\n", 1)
        response = json.loads(line)
        assert response["jsonrpc"] == "2.0" and response["id"] == self.request_id, response
        assert "error" not in response, response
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

    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["mode"] == "simulated" and sources["network_sources_enabled"] is False

    result = probe.tool("search_jobs")["structuredContent"]
    assert result["mode"] == "simulated"
    assert result["window_days"] == 7
    assert [job["id"] for job in result["recent"]] == [
        "elixir-remoto", "fullstack-ja-enviada", "dotnet-curitiba",
    ]
    assert [job["id"] for job in result["undated"]] == ["produto-sem-data"]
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
    assert founding["recent"] == founding["undated"] == []

    return {
        "protocol": VERSION,
        "mode": result["mode"],
        "tools": sorted(tool["name"] for tool in tools),
        "recent": [job["id"] for job in result["recent"]],
        "undated": [job["id"] for job in result["undated"]],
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


def verify_live(probe, expected):
    discover = probe.request("server/discover")
    assert VERSION in discover["supportedVersions"]
    sources = probe.tool("list_sources")["structuredContent"]
    assert sources["mode"] == "live" and sources["network_sources_enabled"]
    assert sources["guard"] == "canonical"
    assert tuple((source["id"], source["board"]) for source in sources["sources"]) == expected

    result = probe.tool("search_jobs", limit=20)["structuredContent"]
    assert result["mode"] == "live" and result["history_checked"] is False
    assert tuple((source["id"], source["board"]) for source in result["sources"]) == expected
    now = datetime.fromisoformat(result["reference_time"])
    for job in result["recent"]:
        date = datetime.fromisoformat(job["publication"]["date"])
        assert timedelta(0) <= now - date <= timedelta(days=7)
        basis = {"greenhouse": "original_first", "ashby": "original_last"}
        assert job["publication"]["basis"] == basis[job["source"]]
    assert all(job["publication"]["date"] is None for job in result["undated"])

    jobs = result["recent"] + result["undated"]
    assert len({job["id"] for job in jobs}) == len(jobs)
    by_board = {}
    curitiba_by_modality = {}
    for bucket in ("recent", "undated"):
        for job in result[bucket]:
            board = job["id"].split("-", 2)[1]
            counts = by_board.setdefault(board, {"recent": 0, "undated": 0})
            counts[bucket] += 1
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
        "results_by_board": by_board,
        "curitiba_by_modality": curitiba_by_modality,
        "truncated": result["truncated"],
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
    modes.add_argument("--live", action="store_true", help="Query the real VTEX board once.")
    modes.add_argument("--expanded", action="store_true", help="Query the four proposed boards once.")
    modes.add_argument("--targeted", action="store_true", help="Query the fintech/Curitiba pilot once.")
    modes.add_argument("--international", action="store_true", help="Query the international pilot once.")
    options = parser.parse_args()
    variants = (
        (options.live, VTEX_BOARD),
        (options.expanded, EXPANDED_BOARDS),
        (options.targeted, TARGETED_BOARDS),
        (options.international, INTERNATIONAL_BOARDS),
    )
    boards = next((batch for enabled, batch in variants if enabled), None)
    with tempfile.TemporaryDirectory() as tmp:
        env = {key: val for key, val in os.environ.items() if not key.startswith("VAGAS_")}
        if options.live_no_guard:
            path = os.path.join(tmp, "posting_guard.py")
            checks = [
                run(
                    {**env, **board_environment(batch, path)},
                    lambda probe, expected=batch: verify_missing_guard(probe, expected),
                    timeout=6,
                )
                for batch in (TARGETED_BOARDS, INTERNATIONAL_BOARDS)
            ]
            print(json.dumps({"mode": "live", "guard": "unavailable", "checks": checks}))
            return
        if boards:
            path = os.environ.get("VAGAS_POSTING_GUARD")
            if not path or not os.path.isabs(path) or not os.path.isfile(path):
                parser.error("live probes require VAGAS_POSTING_GUARD pointing to the canonical script")
            env.update(board_environment(boards, path))
            verify_server = lambda probe: verify_live(probe, boards)
        else:
            verify_server = verify
        print(json.dumps(run(env, verify_server, timeout=55 if boards else 6), ensure_ascii=False))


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


def run(env, verify_server, timeout):
    with tempfile.TemporaryFile() as stderr:
        with subprocess.Popen(
            COMMAND, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=stderr,
            env=env,
        ) as process:
            try:
                probe = Probe(process, timeout)
                outcome = verify_server(probe)
                process.stdin.close()
                assert process.wait(timeout=5) == 0
                assert not probe.pending and not process.stdout.read(1), "extra stdout output"
            except Exception:
                if process.poll() is None:
                    process.kill()
                    process.wait()
                stderr.seek(0)
                diagnostic = stderr.read(4096).decode(errors="replace")
                if diagnostic:
                    print(diagnostic, file=sys.stderr)
                raise

    return outcome


if __name__ == "__main__":
    main()
