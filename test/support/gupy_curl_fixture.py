#!/usr/bin/python3 -B
"""Fake curl for a network-isolated smoke test of the real Gupy subprocess path."""

import json
import sys


argv = sys.argv[1:]


def option(name):
    return argv[argv.index(name) + 1]


def emit(status, result=None):
    body = "" if result is None else "data: " + json.dumps(result) + "\n\n"
    headers = "" if result is None else "text/event-stream"
    sys.stdout.write(body + f"\n--vagas-gupy-response--\n{status}\n\n{headers}\n")


assert argv[0] == "--disable"
assert argv[-2:] == ["--", "https://candidates.mcp.api.gupy.io/mcp"]
assert option("--proto") == "=https"
assert option("--noproxy") == "*"
assert option("--max-time") == "4"
assert option("--max-filesize") == "262144"
assert "--retry" not in argv and "--location" not in argv

request = json.loads(option("--data-binary"))
method = request["method"]
params = request["params"]
if method == "initialize":
    assert request["id"] == 1 and params["protocolVersion"] == "2025-11-25"
    emit(200, {"jsonrpc": "2.0", "id": 1, "result": {
        "protocolVersion": "2025-11-25", "capabilities": {"tools": {}},
    }})
elif method == "notifications/initialized":
    assert "id" not in request
    emit(202)
else:
    assert method == "tools/call" and request["id"] == 2 and params == {
        "name": "search_jobs", "arguments": {"term": "desenvolvedor backend C#", "limit": 3},
    }
    jobs = {"data": {"data": [{
        "id": 42, "name": "Backend Engineer", "careerPageName": "Empresa fictícia",
        "jobUrl": "https://empresa-ficticia.gupy.io/jobs/42",
        "city": "Curitiba", "country": "BR", "workplaceType": "Hybrid",
        "description": "<p>Desenvolva APIs para um produto interno em C#.</p>",
    }], "pagination": {"total": 1, "offset": 0, "limit": 3}}}
    emit(200, {"jsonrpc": "2.0", "id": 2, "result": {
        "content": [{"type": "text", "text": json.dumps(jobs)}],
    }})
