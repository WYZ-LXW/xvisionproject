from __future__ import annotations

from pathlib import Path
from typing import Any

from sizector_backend.ai.conditioning import encode_text_conditioning
from sizector_backend.ai.latent import create_empty_latent
from sizector_backend.ai.model_manager import load_sd15_model, resolve_model_path
from sizector_backend.ai.node_params import param_value
from sizector_backend.ai.samplers.sd15_sampler import sample_sd15_latent
from sizector_backend.ai.vae import decode_sd15_latent
from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def _token(context: RuntimeContext, type_id: str, node: JsonMap, extra: JsonMap | None = None) -> JsonMap:
    payload = {
        "type": type_id,
        "nodeId": node.get("id", ""),
        "nodeType": node.get("type", ""),
    }
    if extra:
        payload.update(extra)
    return context.put_value(type_id, payload)


def _image_size_from_payload(payload: JsonMap, workspace_root: Path) -> tuple[int, int]:
    path_value = payload.get("path")
    if not isinstance(path_value, str) or not path_value:
        return 512, 512

    image_path = workspace_root / Path(path_value)
    try:
        with image_path.open("rb") as handle:
            signature = handle.read(24)
    except OSError:
        return 512, 512

    if signature.startswith(b"\x89PNG\r\n\x1a\n") and len(signature) >= 24:
        import struct

        return struct.unpack(">II", signature[16:24])

    return 512, 512


def execute(node: JsonMap, inputs: list[JsonMap], context: RuntimeContext) -> list[JsonMap]:
    executor = node.get("executor") or node.get("type")
    workspace_root = context.workspace_root

    if executor == "LoadCheckpoint":
        checkpoint = param_value(node, "ckpt_name", "model.safetensors")
        checkpoint_path = resolve_model_path(context.workspace_root, str(checkpoint))
        bundle = load_sd15_model(context, checkpoint_path, node)
        model = context.put_value(
            "MODEL",
            {
                "family": "sd15",
                "checkpoint": str(checkpoint_path),
                "bundle": bundle,
            },
        )
        model_handle = model["payload"]["handle"]
        return [
            model,
            _token(context, "CLIP", node, {"family": "sd15", "model_handle": model_handle}),
            _token(context, "VAE", node, {"family": "sd15", "model_handle": model_handle}),
        ]

    if executor == "CLIPTextEncode":
        text = param_value(node, "text", "")
        clip_payload = context.payload_from_value(inputs[0], "CLIP") if inputs else {}
        return [encode_text_conditioning(context, node, clip_payload, str(text))]

    if executor == "EmptyLatentImage":
        return [create_empty_latent(context,
                                    node,
                                    param_value(node, "width", 512),
                                    param_value(node, "height", 512),
                                    param_value(node, "batch_size", 1))]

    if executor == "KSampler":
        model_payload = context.payload_from_value(inputs[0], "MODEL")
        positive_payload = context.payload_from_value(inputs[1], "CONDITIONING")
        negative_payload = context.payload_from_value(inputs[2], "CONDITIONING")
        latent_payload = context.payload_from_value(inputs[3], "LATENT")
        return [sample_sd15_latent(context, node, model_payload, positive_payload, negative_payload, latent_payload)]

    if executor == "VAEDecode":
        latent_payload = context.payload_from_value(inputs[0], "LATENT") if inputs else {}
        vae_payload = context.payload_from_value(inputs[1], "VAE") if len(inputs) > 1 else {}
        return [decode_sd15_latent(context, node, latent_payload, vae_payload)]

    if executor == "VAEEncode":
        image_payload = context.payload_from_value(inputs[0], "IMAGE") if inputs else {}
        width, height = _image_size_from_payload(image_payload, workspace_root)
        return [
            _token(
                context,
                "LATENT",
                node,
                {
                    "source": image_payload,
                    "width": width,
                    "height": height,
                    "batch_size": 1,
                },
            )
        ]

    raise ValueError(f"Python executor is not implemented: {executor}")
