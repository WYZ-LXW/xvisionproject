from __future__ import annotations

from typing import Any

from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def _clamp_dimension(value: Any) -> int:
    value_int = int(value)
    value_int = max(64, min(value_int, 2048))
    return max(64, value_int - value_int % 8)


def create_empty_latent(context: RuntimeContext, node: JsonMap, width: Any, height: Any, batch_size: Any) -> JsonMap:
    try:
        import torch
    except ImportError as exc:
        raise RuntimeError("Missing torch dependency required to create a LATENT object.") from exc

    width_int = _clamp_dimension(width)
    height_int = _clamp_dimension(height)
    batch_int = max(1, int(batch_size))
    device = "cuda" if torch.cuda.is_available() else "cpu"
    dtype = torch.float16 if device == "cuda" else torch.float32
    shape = (batch_int, 4, height_int // 8, width_int // 8)

    context.emit_event("latent_created",
                       f"Empty latent created: {width_int}x{height_int}, batch={batch_int}.",
                       code="latent_created",
                       node=node)

    return context.put_value(
        "LATENT",
        {
            "family": "sd15",
            "width": width_int,
            "height": height_int,
            "batch_size": batch_int,
            "tensor": torch.zeros(shape, device=device, dtype=dtype),
            "shape": list(shape),
        },
    )

