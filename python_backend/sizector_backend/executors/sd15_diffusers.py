from __future__ import annotations

from typing import Any

from sizector_backend.ai.samplers.sd15_sampler import sample_sd15_latent
from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def run_text_to_image(node: JsonMap, inputs: list[JsonMap], context: RuntimeContext) -> list[JsonMap]:
    if len(inputs) < 4:
        raise RuntimeError("KSampler requires model, positive, negative, and latent inputs.")

    model_payload = context.payload_from_value(inputs[0], "MODEL")
    positive_payload = context.payload_from_value(inputs[1], "CONDITIONING")
    negative_payload = context.payload_from_value(inputs[2], "CONDITIONING")
    latent_payload = context.payload_from_value(inputs[3], "LATENT")
    return [sample_sd15_latent(context, node, model_payload, positive_payload, negative_payload, latent_payload)]

