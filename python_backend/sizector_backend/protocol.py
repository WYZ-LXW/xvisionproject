from __future__ import annotations

import json
import sys
from typing import Any


JsonMap = dict[str, Any]


def read_requests() -> Any:
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        yield json.loads(line)


def write_response(response: JsonMap) -> None:
    sys.stdout.write(json.dumps(response, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def ok(request_id: str, values: list[JsonMap] | None = None) -> JsonMap:
    return {
        "id": request_id,
        "ok": True,
        "values": values or [],
    }


def error(request_id: str, message: str) -> JsonMap:
    return {
        "id": request_id,
        "ok": False,
        "error": message,
    }


def event(kind: str,
          message: str,
          severity: str = "info",
          code: str | None = None,
          node: JsonMap | None = None,
          extra: JsonMap | None = None) -> JsonMap:
    node = node or {}
    payload: JsonMap = {
        "event": "runtime",
        "kind": kind,
        "severity": severity,
        "code": code or kind,
        "nodeId": node.get("id", ""),
        "nodeType": node.get("type", ""),
        "message": message,
    }
    if extra:
        payload.update(extra)
    return payload


def write_event(payload: JsonMap) -> None:
    write_response(payload)


def value(type_id: str, payload: JsonMap | None = None) -> JsonMap:
    return {
        "type": type_id,
        "payload": payload or {},
    }
