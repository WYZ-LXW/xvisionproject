from __future__ import annotations

from typing import Any


JsonMap = dict[str, Any]


def param(node: JsonMap, name: str, fallback: Any = None) -> JsonMap:
    for item in node.get("params", []):
        if item.get("name") == name:
            return item
    return {"value": fallback}


def param_value(node: JsonMap, name: str, fallback: Any = None) -> Any:
    return param(node, name, fallback).get("value", fallback)


def enum_param_value(node: JsonMap, name: str, fallback: str) -> str:
    item = param(node, name, fallback)
    value_id = item.get("value", fallback)
    options = item.get("options", [])
    if isinstance(value_id, int) and 0 <= value_id < len(options):
        return str(options[value_id])
    return str(value_id)

