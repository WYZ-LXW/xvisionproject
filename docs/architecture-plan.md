# Architecture Plan

This project is moving toward a native Qt/QML node-based image workflow tool.
The product direction is not to rewrite every AI operator in C++, and not to be
only a thin ComfyUI skin. The intended shape is a native image processing
workbench with a clean graph model and pluggable runtimes.

## Core Concepts

- `NodeDefinition`: describes a node type. It owns inputs, outputs, parameters,
  category, display title, and runtime metadata.
- `NodeInstance`: describes a node placed on the canvas. It owns id, type,
  position, parameter values, and execution state.
- `Connection`: describes a directed link from one output port to one input port.
- `GraphDocument`: describes the saved workflow. It should store instances,
  connections, viewport metadata, and schema version, not full node definitions.
- `NodeSchemaRegistry`: owns available node definitions and hydrates node instances
  when a workflow is loaded.
- `Runtime`: executes a graph snapshot. `LocalCppRuntime` is the first local
  runtime; later runtimes can adapt ComfyUI, Python, cloud execution, or private
  device protocols.
- `DataTypeRegistry`: owns data-flow port types, colors, and compatibility
  checks.
- `RuntimeValue`: carries typed execution data between nodes.
- `RuntimeResult`: carries executor success/failure plus output values.
- `NodeExecutionBackend`: adapts a node execution request to a concrete backend
  such as local C++ or a Python process.
- `Python RuntimeContext`: owns Python-side runtime objects and heavyweight
  caches. C++ receives lightweight handles, while Python nodes can resolve those
  handles back to local model, conditioning, latent, or artifact objects.

## Current Refactor Boundary

The first stage keeps the existing UI and local C++ execution path working.
It introduces `NodeSchemaRegistry` and changes workflow persistence so saved nodes
store instance data plus `paramValues` instead of copying full input/output/param
definitions into every workflow file.

## Current State

- The UI supports canvas panning, zooming, node creation, node dragging, typed
  ports, magnetic connections, parameter controls, previews, and workflow
  save/load.
- The local image path supports loading, previewing, saving, and a first group of
  basic image-processing operators.
- The first Python SD1.5 text-to-image path has been tested with a local
  single-file checkpoint and now uses Python-side runtime objects instead of a
  single monolithic pipeline call.
- `cameracontrol.*` is temporary internal-camera test code and should not drive
  the product architecture yet.
- `ConfigManager` has been removed. `NodeSchemaRegistry` is now the node-definition
  entry point.
- `GraphExecutor` is a compatibility wrapper around `LocalCppRuntime`.
- Local C++ executors are grouped under `executors/`.
- Python backend protocol scaffolding now lives under `python_backend/`.
- Node definitions can declare an optional `group` field. The UI uses it to build
  deeper add-node menus without changing the core workflow document format.

## Near-Term Roadmap

1. Keep `LoadImage -> ResizeImage -> SaveImage` stable as the local MVP path.
2. Split node definitions from workflow instances.
3. Add schema versioning and legacy workflow loading.
4. Add runtime-level node state: idle, queued, running, succeeded, failed.
5. Add cancellation and background execution.
6. Stabilize the Python backend protocol adapter after the local runtime
   contract is stable.
7. Add a ComfyUI runtime adapter after the document model is stable.

## Design Patterns

- Registry for node definitions.
- Factory for local node executor creation.
- Strategy or Adapter for different runtimes.
- Observer through Qt signals for execution state and preview updates.
- Command objects later for undo and redo.

## Backend Runtime Direction

The runtime is moving away from hard-coded local execution. `LocalExecutionWorker`
now dispatches through backend adapters:

- `LocalCppBackend` wraps the existing C++ `NodeFactory` executors.
- `PythonBackendClient` starts `python_backend/flowgraph_backend/server.py` on
  demand with `QProcess`.
- Python executable selection is explicit: `SIZ_PYTHON` has the highest
  priority, then `settings/runtime.json`, then the system `python` on `PATH`.
- The first Python protocol uses JSON Lines over stdin/stdout. Each request is a
  single JSON object and each response is a single JSON object.
- Python backend diagnostics also use JSON Lines. Event objects are emitted by
  Python, intercepted by `PythonBackendClient`, forwarded through Qt signals,
  and appended to the QML diagnostics dialog.
- Large data should move through file artifacts under `data/cache/...` instead
  of being embedded in JSON. The first stub supports image artifacts by path.
- Python-side runtime data moves through object handles. `LoadCheckpoint`,
  `CLIPTextEncode`, `EmptyLatentImage`, and `KSampler` register objects in the
  process-local `RuntimeContext`; downstream Python nodes resolve those handles
  before executing.
- AI placeholder nodes now use the Python backend by default. The local C++
  placeholder executors remain available as a rollback path.
- SD1.5 single-file checkpoints are supported by a first Diffusers executor.
  The current AI demo now uses real internal objects: `LoadCheckpoint` loads and
  caches model components, `CLIPTextEncode` produces prompt embeddings,
  `EmptyLatentImage` creates a latent tensor, `KSampler` denoises with UNet and
  scheduler objects, and `VAEDecode` decodes latent tensors to image artifacts.

The Python backend is intentionally kept inside this repository for now. It can
be opened directly in PyCharm as `python_backend/`. Once the protocol becomes
stable, it can be split into a separate project if needed.

## Progress Log

### 2026-05-18

- Added `RuntimeValue` and `RuntimeResult` for typed execution data and explicit
  executor failures.
- Added `DataTypeRegistry` and connected C++/QML type checks and port colors.
- Added schema and runtime diagnostics in the QML shell.
- Added `NodeExecutionBackend`, `LocalCppBackend`, and `PythonBackendClient`.
- Added `python_backend/` with a JSON Lines protocol stub and AI placeholder
  executors.
- Switched `LoadCheckpoint`, `CLIPTextEncode`, `EmptyLatentImage`, `KSampler`,
  `VAEDecode`, and `VAEEncode` to the Python backend.
- Added `workflow/python_ai_placeholder.json` as a small protocol-loop workflow:
  Python AI placeholders produce an image artifact, then the local C++ preview
  node consumes it.
- Added a first real SD1.5 Diffusers path for
  `python_backend/models/v1-5-pruned-emaonly-fp16.safetensors`.
- Added `workflow/sd15_text_to_image.json` for the first real model smoke test.
- Added `settings/runtime.json` so the Qt app can launch the conda Python
  environment that owns the AI dependencies.
- Added `python_backend/requirements-sd15.txt` and a runtime preflight that
  rejects incompatible Transformers 5.x CLIPTextModel layouts for the SD1.5
  single-file loader.
- Added Python `RuntimeContext` and `ObjectStore`; AI nodes now pass process-local
  handles instead of embedding all runtime state directly in JSON payloads.
- Added backend diagnostic events for Python runtime info, node start/finish,
  model loading, sampling progress, image saving, and Python node errors.
- Refactored the SD1.5 demo from a one-call Diffusers pipeline into a small
  ComfyUI-style object chain under `python_backend/flowgraph_backend/ai/`:
  model manager, conditioning, latent creation, sampler, and VAE decode.

### 2026-05-19

- Confirmed the SD1.5 Python workflow can generate different images from
  different prompts in the user's local conda environment.
- Added optional node grouping metadata for schema-driven menu organization.
- Reorganized the Image node family into `IO`, `Preprocessing`, `Composition`,
  and `Mask` groups.
- Updated the canvas right-click menu to support
  `Add Node -> Category -> Group -> Node` while keeping flat categories as a
  fallback.
- Updated the search popup flattening logic so grouped nodes still search by
  node title, id, category, and group path.
- Added desktop-style workflow file operations: new workflow, save current file,
  first-time save, and save as.
- Added the first adjustment/filter image operators:
  brightness/contrast, gamma correction, invert, threshold, blur, and sharpen.

### 2026-05-21

- Added document-change signals to the node and connection models so workflow
  dirty state is driven by graph edits instead of UI guesses.
- Added workflow dirty state to `WorkflowManager`; the title/header and Save
  button now indicate unsaved changes.
- Replaced the property-panel refresh counter with selected-node data refreshed
  through model signals.
- Made diagnostic messages selectable so runtime errors and tracebacks can be
  copied for searching or sharing.
- Added `settings/runtime.example.json` and ignored local `settings/runtime.json`
  so machine-specific Python paths stay out of source control.
- Extracted shared `ParamEditor.qml` so node cards and the right-side property
  panel use the same parameter editing controls.
- Enabled parameter editing from the property panel and added multiline string
  support for prompt-style fields such as `CLIPTextEncode.text`.
- Moved Python execution behind a long-lived `PythonBackendSession` so the
  Python process, `RuntimeContext`, and model/object caches can survive across
  repeated Run clicks.
- Added an in-memory execution cache keyed by node type, backend/executor,
  parameter values, file metadata, port schema, and upstream output signatures.
- Added `cached` node state display for reused node outputs and removed the
  fixed 60-second Python response timeout in favor of cancel-aware waiting.
- Added explicit runtime cache policy metadata in `nodes_config.json`:
  cacheable pure nodes use `cache: true`, while terminal side-effect nodes such
  as save/preview use `cache: false` and `sideEffect: true`.
- Added runtime controls for clearing the execution cache and restarting the
  Python backend; backend restart also clears execution cache so stale Python
  object handles cannot be reused.
- Added cache hit/miss and runtime control events to the shared diagnostics
  stream.
- Renamed the Python backend package from `sizector_backend` to
  `flowgraph_backend` and updated C++ launch paths/imports.
- Formalized workflow document migration: missing-version legacy documents are
  treated as v1 and loaded through the v2 schema path, while unsupported future
  versions are rejected.
- Removed `nodeId` from pure-node execution cache keys so duplicate nodes with
  identical inputs and parameters can share cached outputs.
- Rehydrates cached preview images for the current node when cached IMAGE output
  is reused.
- Changed global MSAA from hard-coded 8x to configurable samples with a 4x
  default; `SIZ_MSAA_SAMPLES` or `settings/runtime.json` can override it.
- Normalized bundled workflow examples to schemaVersion 2 instance documents.
- Added a first real Queue/History loop in the workspace sidebar. Queue entries
  capture workflow JSON snapshots, can be started sequentially, and completed
  runs are recorded with status, duration, diagnostics count, and rerun support.
- Added `WorkflowManager` snapshot helpers so UI-level execution requests can
  store and reload compact workflow documents without going through temporary
  files.
- Refined queue snapshot loading for the single-document interim state: empty
  untitled canvases can be replaced directly, unsaved user edits show a
  save/discard/cancel dialog, and transient queue/history snapshots can be
  replaced by the next queued item without repeated prompts.
- Fixed queue execution ownership: ordinary `Run` now executes only the active
  workflow tab and no longer drains queued jobs afterward. The top toolbar queue
  action is now an explicit enqueue action, while the workspace Queue panel owns
  queue starting.
- Added a first multi-workflow tab shell. Tabs store compact workflow snapshots,
  file URL, dirty state, and transient queue/history state; switching tabs
  restores the selected snapshot into the existing graph model as an interim
  bridge before a full multi-document model is introduced.

### 2026-05-23

- Hardened the first multi-tab shell: property panel text now guards against
  transient missing node fields, empty workflows are blocked from queue enqueue,
  and closing the app prompts when any workflow tab has unsaved changes.
- Added document-scoped preview cache keys. Runtime preview updates now carry a
  document id, nodes request previews by `documentId/nodeId`, and switching tabs
  can rehydrate each tab's own latest preview instead of sharing a global node-id
  cache.
- Tightened multi-tab document behavior: preview nodes now ask the runtime
  whether a preview exists before touching the image provider, workflow dirty
  state is computed by comparing the current document snapshot against its clean
  snapshot, and loading an already-open workflow switches to the existing tab.
- Reordered application object lifetime so the QML engine is destroyed before
  the C++ models/runtimes exposed to QML, preventing dangling QML references
  during shutdown.

### 2026-05-30

- Added real per-tab `WorkflowDocument` ownership through `WorkflowDocumentManager`.
  Each tab now owns its own `NodeModel`, `ConnectionModel`, `WorkflowManager`, and
  runtime instance instead of sharing one visible graph model.
- Added document-scoped undo/redo infrastructure. The first implementation uses
  compact workflow snapshot commands, so add/delete/move nodes, connect/disconnect
  ports, and parameter edits can be undone per tab while preserving the existing
  dirty-state comparison against the saved clean snapshot.
- Load/queue snapshot replacement clears the current tab's undo stack so a user
  cannot accidentally undo back into a previous file or transient queued graph.
- Aligned the C++/QML model resource catalog with the Python model catalog for
  Flux ControlNet resources.
- Retired the old C++ AI placeholder executor route from the local executor
  factory. AI node execution is now expected to go through the Python backend,
  while the local C++ factory remains focused on native image operators.

Next recommended step: harden the command layer with focused command types where
needed, then continue AI expansion with Flux ControlNet/img2img combinations,
depth/pose/lineart preprocessors, and eventually SDXL.

