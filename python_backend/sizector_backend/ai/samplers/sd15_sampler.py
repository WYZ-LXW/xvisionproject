from __future__ import annotations

from typing import Any

from sizector_backend.ai.model_manager import model_from_payload, scheduler_for
from sizector_backend.ai.node_params import enum_param_value, param_value
from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


def _noise_shape(latent_payload: JsonMap, bundle: Any) -> tuple[int, int, int, int]:
    batch_size = int(latent_payload.get("batch_size", 1))
    width = int(latent_payload.get("width", 512))
    height = int(latent_payload.get("height", 512))
    channels = int(getattr(bundle.unet.config, "in_channels", 4))
    return (
        max(1, batch_size),
        channels,
        max(1, height // bundle.vae_scale_factor),
        max(1, width // bundle.vae_scale_factor),
    )


def sample_sd15_latent(context: RuntimeContext,
                       node: JsonMap,
                       model_payload: JsonMap,
                       positive_payload: JsonMap,
                       negative_payload: JsonMap,
                       latent_payload: JsonMap) -> JsonMap:
    bundle = model_from_payload(context, model_payload)
    torch = bundle.torch
    scheduler = scheduler_for(bundle, enum_param_value(node, "sampler", "euler"))

    width = int(latent_payload.get("width", 512))
    height = int(latent_payload.get("height", 512))
    seed = int(param_value(node, "seed", 123456))
    steps = int(param_value(node, "steps", 20))
    cfg = float(param_value(node, "cfg", 7.5))
    denoise = float(param_value(node, "denoise", 1.0))
    denoise = max(0.0, min(denoise, 1.0))

    positive_embeds = positive_payload.get("prompt_embeds")
    negative_embeds = negative_payload.get("prompt_embeds")
    if positive_embeds is None or negative_embeds is None:
        raise RuntimeError("KSampler requires encoded positive and negative CONDITIONING objects.")

    positive_embeds = positive_embeds.to(device=bundle.device, dtype=bundle.dtype)
    negative_embeds = negative_embeds.to(device=bundle.device, dtype=bundle.dtype)
    prompt_embeds = torch.cat([negative_embeds, positive_embeds])

    generator = torch.Generator(device=bundle.device).manual_seed(seed)
    shape = _noise_shape(latent_payload, bundle)
    latents = torch.randn(shape, generator=generator, device=bundle.device, dtype=bundle.dtype)

    scheduler.set_timesteps(steps, device=bundle.device)
    timesteps = scheduler.timesteps
    if denoise < 1.0:
        start = int(round((1.0 - denoise) * len(timesteps)))
        timesteps = timesteps[start:]
    latents = latents * scheduler.init_noise_sigma

    context.emit_event("sampling_started",
                       f"Sampling {width}x{height}, steps={len(timesteps)}, cfg={cfg}.",
                       code="sampling_started",
                       node=node)

    with torch.inference_mode():
        for index, timestep in enumerate(timesteps):
            latent_model_input = torch.cat([latents] * 2)
            latent_model_input = scheduler.scale_model_input(latent_model_input, timestep)

            noise_pred = bundle.unet(
                latent_model_input,
                timestep,
                encoder_hidden_states=prompt_embeds,
            ).sample

            noise_pred_uncond, noise_pred_text = noise_pred.chunk(2)
            noise_pred = noise_pred_uncond + cfg * (noise_pred_text - noise_pred_uncond)
            latents = scheduler.step(noise_pred, timestep, latents).prev_sample

            context.emit_event("sampling_progress",
                               f"Sampling step {index + 1}/{len(timesteps)}.",
                               code="sampling_progress",
                               node=node,
                               extra={"progressCurrent": index + 1, "progressTotal": len(timesteps)})

    context.emit_event("sampling_finished",
                       "Sampling finished.",
                       code="sampling_finished",
                       node=node)

    return context.put_value(
        "LATENT",
        {
            "family": "sd15",
            "model_handle": model_payload.get("model_handle") or model_payload.get("handle"),
            "tensor": latents,
            "width": width,
            "height": height,
            "batch_size": int(latent_payload.get("batch_size", 1)),
            "seed": seed,
            "steps": steps,
            "cfg": cfg,
            "denoise": denoise,
            "source": "sd15_sampler",
        },
    )

