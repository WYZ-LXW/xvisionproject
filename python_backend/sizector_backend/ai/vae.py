from __future__ import annotations

from pathlib import Path
from typing import Any
from uuid import uuid4

from PIL import Image

from sizector_backend.ai.model_manager import model_from_handle, model_from_payload
from sizector_backend.protocol import value
from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def _manual_postprocess(image_tensor: Any) -> Image.Image:
    image_tensor = (image_tensor / 2 + 0.5).clamp(0, 1)
    image_tensor = image_tensor.detach().cpu().permute(0, 2, 3, 1).float().numpy()
    image_array = (image_tensor[0] * 255).round().astype("uint8")
    return Image.fromarray(image_array)


def decode_sd15_latent(context: RuntimeContext, node: JsonMap, latent_payload: JsonMap, vae_payload: JsonMap) -> JsonMap:
    image_path = latent_payload.get("image_path") or latent_payload.get("path")
    if isinstance(image_path, str) and image_path:
        return value("IMAGE", {"path": image_path})

    latents = latent_payload.get("tensor")
    if latents is None:
        raise RuntimeError("VAE Decode requires a LATENT object with tensor data.")

    model_handle = vae_payload.get("model_handle") or latent_payload.get("model_handle")
    if isinstance(model_handle, str) and model_handle:
        bundle = model_from_handle(context, model_handle)
    else:
        bundle = model_from_payload(context, vae_payload)

    context.emit_event("vae_decode_started",
                       "Decoding latent with VAE.",
                       code="vae_decode_started",
                       node=node)

    with bundle.torch.inference_mode():
        decoded = bundle.vae.decode(latents / bundle.vae_scaling_factor, return_dict=False)[0]

    if bundle.image_processor is not None:
        image = bundle.image_processor.postprocess(decoded, output_type="pil")[0]
    else:
        image = _manual_postprocess(decoded)

    relative_path = Path("data/cache/python_backend") / f"{node.get('id', 'vae_decode')}_{uuid4().hex}.png"
    output_path = context.workspace_root / relative_path
    output_path.parent.mkdir(parents=True, exist_ok=True)
    image.save(output_path)

    context.emit_event("image_saved",
                       f"VAE decoded image saved: {relative_path.as_posix()}",
                       code="image_saved",
                       node=node)

    return value("IMAGE", {"path": relative_path.as_posix()})

