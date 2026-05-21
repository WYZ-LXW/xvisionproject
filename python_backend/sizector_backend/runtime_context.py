from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable
from uuid import uuid4


JsonMap = dict[str, Any]


@dataclass
class RuntimeObject:
    type_id: str
    payload: JsonMap
    object_id: str = field(default_factory=lambda: f"obj_{uuid4().hex}")


class ObjectStore:
    def __init__(self) -> None:
        self._objects: dict[str, RuntimeObject] = {}

    def put(self, type_id: str, payload: JsonMap) -> JsonMap:
        stored_payload = dict(payload)
        runtime_object = RuntimeObject(type_id=type_id, payload=stored_payload)
        runtime_object.payload["handle"] = runtime_object.object_id
        runtime_object.payload["type"] = type_id
        self._objects[runtime_object.object_id] = runtime_object
        return {
            "handle": runtime_object.object_id,
            "type": type_id,
        }

    def get(self, handle: str, expected_type: str | None = None) -> RuntimeObject:
        try:
            runtime_object = self._objects[handle]
        except KeyError as exc:
            raise RuntimeError(f"Runtime object was not found: {handle}") from exc

        if expected_type is not None and runtime_object.type_id != expected_type:
            raise RuntimeError(
                f"Runtime object type mismatch for {handle}: "
                f"expected {expected_type}, got {runtime_object.type_id}."
            )

        return runtime_object

    def payload_from_value(self, value: JsonMap, expected_type: str | None = None) -> JsonMap:
        payload = value.get("payload", {})
        if isinstance(payload, dict):
            handle = payload.get("handle")
            if isinstance(handle, str) and handle:
                return self.get(handle, expected_type).payload
            return payload
        return {}


class RuntimeContext:
    def __init__(self, workspace_root: Path, event_writer: Callable[[JsonMap], None] | None = None) -> None:
        self.workspace_root = workspace_root
        self.objects = ObjectStore()
        self.cache: dict[str, Any] = {}
        self._event_writer = event_writer

    def put_value(self, type_id: str, payload: JsonMap) -> JsonMap:
        from sizector_backend.protocol import value

        return value(type_id, self.objects.put(type_id, payload))

    def payload_from_value(self, value: JsonMap, expected_type: str | None = None) -> JsonMap:
        return self.objects.payload_from_value(value, expected_type)

    def emit_event(self,
                   kind: str,
                   message: str,
                   severity: str = "info",
                   code: str | None = None,
                   node: JsonMap | None = None,
                   extra: JsonMap | None = None) -> None:
        if not self._event_writer:
            return

        from sizector_backend.protocol import event

        self._event_writer(event(kind, message, severity, code, node, extra))
