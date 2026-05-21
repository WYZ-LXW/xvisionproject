from __future__ import annotations

from importlib import metadata
from pathlib import Path
import sys
import traceback

PACKAGE_ROOT = Path(__file__).resolve().parents[1]
if str(PACKAGE_ROOT) not in sys.path:
    sys.path.insert(0, str(PACKAGE_ROOT))

from sizector_backend.executors.ai_placeholders import execute
from sizector_backend.protocol import error, ok, read_requests, write_event, write_response
from sizector_backend.runtime_context import RuntimeContext


def _package_version(package: str) -> str:
    try:
        return metadata.version(package)
    except metadata.PackageNotFoundError:
        return "not installed"


def _runtime_info_message() -> str:
    torch_version = _package_version("torch")
    cuda_info = "unknown"
    try:
        import torch

        cuda_info = f"available={torch.cuda.is_available()}"
        if torch.version.cuda:
            cuda_info += f", cuda={torch.version.cuda}"
    except Exception as exc:
        cuda_info = f"unavailable ({exc})"

    return (
        f"Python backend ready: python={sys.version.split()[0]}, "
        f"torch={torch_version}, diffusers={_package_version('diffusers')}, "
        f"transformers={_package_version('transformers')}, cuda={cuda_info}"
    )


def main() -> int:
    workspace_root = Path.cwd()
    context = RuntimeContext(workspace_root, event_writer=write_event)
    context.emit_event("runtime_info", _runtime_info_message(), code="runtime_info")

    for request in read_requests():
        request_id = str(request.get("id", ""))
        try:
            method = request.get("method")
            if method != "execute_node":
                write_response(error(request_id, f"Unsupported method: {method}"))
                continue

            node = request.get("node", {})
            inputs = request.get("inputs", [])
            context.emit_event("node_started",
                               f"{node.get('title') or node.get('type') or 'Node'} started.",
                               code="node_started",
                               node=node)
            values = execute(node, inputs, context)
            context.emit_event("node_finished",
                               f"{node.get('title') or node.get('type') or 'Node'} finished.",
                               code="node_finished",
                               node=node)
            write_response(ok(request_id, values))
        except Exception as exc:
            trace = traceback.format_exc()
            context.emit_event("node_error",
                               str(exc),
                               severity="error",
                               code="node_error",
                               node=request.get("node", {}) if isinstance(request, dict) else {},
                               extra={"traceback": trace})
            print(trace, file=sys.stderr)
            write_response(error(request_id, str(exc)))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
