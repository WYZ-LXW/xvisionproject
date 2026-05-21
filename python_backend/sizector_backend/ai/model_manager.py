from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Any

from sizector_backend.runtime_context import RuntimeContext


JsonMap = dict[str, Any]


@dataclass
class SD15ModelBundle:
    checkpoint_path: Path
    pipeline: Any
    torch: Any
    device: str
    dtype: Any
    scheduler_classes: dict[str, Any]
    scheduler_config: Any
    vae_scale_factor: int
    vae_scaling_factor: float

    @property
    def tokenizer(self) -> Any:
        return self.pipeline.tokenizer

    @property
    def text_encoder(self) -> Any:
        return self.pipeline.text_encoder

    @property
    def unet(self) -> Any:
        return self.pipeline.unet

    @property
    def vae(self) -> Any:
        return self.pipeline.vae

    @property
    def image_processor(self) -> Any:
        return getattr(self.pipeline, "image_processor", None)


def _import_sd15_runtime() -> tuple[Any, Any, dict[str, Any]]:
    try:
        import torch
        from diffusers import (
            DPMSolverMultistepScheduler,
            EulerAncestralDiscreteScheduler,
            EulerDiscreteScheduler,
            HeunDiscreteScheduler,
            StableDiffusionPipeline,
        )
        from transformers import CLIPTextConfig, CLIPTextModel
    except ImportError as exc:
        missing = exc.name or "diffusers runtime dependency"
        raise RuntimeError(
            "Missing Python dependency for SD1.5 generation: "
            f"{missing}. Install PyTorch with the CUDA build that matches your "
            "machine, then install diffusers, transformers, accelerate, and "
            "safetensors."
        ) from exc

    if not hasattr(CLIPTextModel(CLIPTextConfig()), "text_model"):
        raise RuntimeError(
            "The installed transformers package is not compatible with the "
            "current SD1.5 single-file Diffusers loader: CLIPTextModel has no "
            "`text_model` attribute. Use a Transformers 4.x build for this "
            "path, for example: python -m pip install \"transformers>=4.41.2,<5\"."
        )

    scheduler_classes = {
        "euler": EulerDiscreteScheduler,
        "euler_ancestral": EulerAncestralDiscreteScheduler,
        "heun": HeunDiscreteScheduler,
        "dpmpp_2m": DPMSolverMultistepScheduler,
    }
    return torch, StableDiffusionPipeline, scheduler_classes


def resolve_model_path(workspace_root: Path, path_value: str) -> Path:
    if not path_value:
        raise RuntimeError("Checkpoint path is empty.")

    candidate = Path(path_value)
    if candidate.is_absolute():
        return candidate

    workspace_candidate = workspace_root / candidate
    if workspace_candidate.exists():
        return workspace_candidate

    model_candidate = workspace_root / "python_backend" / "models" / candidate.name
    if model_candidate.exists():
        return model_candidate

    return workspace_candidate


def _local_config_file(checkpoint_path: Path) -> Path | None:
    candidates = [
        checkpoint_path.with_suffix(".yaml"),
        checkpoint_path.parent / "v1-inference.yaml",
        checkpoint_path.parent / "sd-v1-inference.yaml",
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate
    return None


def _vae_scale_factor(pipeline: Any) -> int:
    block_channels = getattr(pipeline.vae.config, "block_out_channels", None)
    if not block_channels:
        return 8
    return 2 ** (len(block_channels) - 1)


def _vae_scaling_factor(pipeline: Any) -> float:
    return float(getattr(pipeline.vae.config, "scaling_factor", 0.18215))


def _model_cache_key(checkpoint_path: Path, device: str, dtype_name: str) -> str:
    return f"sd15_model::{checkpoint_path.resolve()}::{device}::{dtype_name}"


def load_sd15_model(context: RuntimeContext, checkpoint_path: Path, node: JsonMap | None = None) -> SD15ModelBundle:
    if not checkpoint_path.exists():
        raise RuntimeError(f"Checkpoint file was not found: {checkpoint_path}")

    torch, pipeline_class, scheduler_classes = _import_sd15_runtime()
    device = "cuda" if torch.cuda.is_available() else "cpu"
    dtype = torch.float16 if device == "cuda" else torch.float32
    dtype_name = "float16" if device == "cuda" else "float32"
    cache_key = _model_cache_key(checkpoint_path, device, dtype_name)

    if cache_key in context.cache:
        return context.cache[cache_key]

    context.emit_event("model_loading",
                       f"Loading SD1.5 checkpoint: {checkpoint_path.name}",
                       code="model_loading",
                       node=node)

    load_kwargs: dict[str, Any] = {
        "torch_dtype": dtype,
        "local_files_only": True,
        "safety_checker": None,
        "requires_safety_checker": False,
    }
    config_file = _local_config_file(checkpoint_path)
    if config_file is not None:
        load_kwargs["original_config_file"] = str(config_file)

    try:
        pipeline = pipeline_class.from_single_file(str(checkpoint_path), **load_kwargs)
    except Exception as exc:
        raise RuntimeError(
            "Failed to load SD1.5 checkpoint with Diffusers. "
            "Make sure this is a normal Stable Diffusion 1.x single-file "
            "checkpoint and that the Diffusers dependencies are compatible."
            f" Details: {exc}"
        ) from exc

    pipeline = pipeline.to(device)
    try:
        pipeline.enable_attention_slicing()
    except Exception:
        pass

    bundle = SD15ModelBundle(
        checkpoint_path=checkpoint_path,
        pipeline=pipeline,
        torch=torch,
        device=device,
        dtype=dtype,
        scheduler_classes=scheduler_classes,
        scheduler_config=pipeline.scheduler.config,
        vae_scale_factor=_vae_scale_factor(pipeline),
        vae_scaling_factor=_vae_scaling_factor(pipeline),
    )
    context.cache[cache_key] = bundle

    context.emit_event("model_ready",
                       f"SD1.5 checkpoint ready on {device}.",
                       code="model_ready",
                       node=node)
    return bundle


def model_from_payload(context: RuntimeContext, payload: JsonMap) -> SD15ModelBundle:
    bundle = payload.get("bundle")
    if isinstance(bundle, SD15ModelBundle):
        return bundle

    checkpoint = payload.get("checkpoint", "")
    checkpoint_path = resolve_model_path(context.workspace_root, str(checkpoint))
    return load_sd15_model(context, checkpoint_path)


def model_from_handle(context: RuntimeContext, model_handle: str) -> SD15ModelBundle:
    model_payload = context.objects.get(model_handle, "MODEL").payload
    return model_from_payload(context, model_payload)


def scheduler_for(bundle: SD15ModelBundle, sampler_name: str) -> Any:
    scheduler_class = bundle.scheduler_classes.get(sampler_name)
    if scheduler_class is None:
        scheduler_class = bundle.scheduler_classes["euler"]
    return scheduler_class.from_config(bundle.scheduler_config)

# numpy版本1.26.3在最后一行会报错，版本不是availabele的，要检查

