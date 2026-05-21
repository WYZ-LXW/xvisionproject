from __future__ import annotations

from typing import Any

from sizector_backend.ai.model_manager import model_from_handle
from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def encode_text_conditioning(context: RuntimeContext, node: JsonMap, clip_payload: JsonMap, text: str) -> JsonMap:
    model_handle = clip_payload.get("model_handle")
    if not isinstance(model_handle, str) or not model_handle:
        raise RuntimeError("CLIP input does not reference a loaded model.")

    bundle = model_from_handle(context, model_handle)
    tokenizer = bundle.tokenizer
    text_encoder = bundle.text_encoder
    torch = bundle.torch

    context.emit_event("conditioning_started",
                       "Encoding text conditioning.",
                       code="conditioning_started",
                       node=node)

    text_inputs = tokenizer(
        text,
        padding="max_length",
        max_length=tokenizer.model_max_length,
        truncation=True,
        return_tensors="pt",
    )
    input_ids = text_inputs.input_ids.to(bundle.device)
    with torch.inference_mode():
        prompt_embeds = text_encoder(input_ids)[0]
    prompt_embeds = prompt_embeds.to(device=bundle.device, dtype=bundle.dtype)

    context.emit_event("conditioning_finished",
                       "Text conditioning encoded.",
                       code="conditioning_finished",
                       node=node)

    return context.put_value(
        "CONDITIONING",
        {
            "family": "sd15",
            "text": text,
            "model_handle": model_handle,
            "prompt_embeds": prompt_embeds,
        },
    )

