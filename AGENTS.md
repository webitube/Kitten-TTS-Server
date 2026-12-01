# AGENTS.md — Kitten-TTS-Server

Guidance for AI agents working on this codebase.

## Project Overview

Kitten-TTS-Server is a FastAPI-based text-to-speech server wrapping the KittenTTS ONNX engine. It provides a REST API (`/tts`, OpenAI-compatible `/v1/audio/speech`), hot-swappable model switching across the KittenTTS model family, and a self-contained web UI. Designed for low-resource and edge devices (Raspberry Pi 5, CPU-only) with optional NVIDIA GPU acceleration.

## Architecture

```
server.py          # FastAPI app: routes, lifespan, static file serving, CORS
engine.py          # TTS core: model loading, ONNX inference, hot-swap, model registry
config.py          # YAML config manager (singleton `config_manager`), defaults, helpers
models.py          # Pydantic request/response models
utils.py           # Audio processing (PyDub, librosa, torchaudio), text chunking, perf monitor
config.yaml        # Runtime configuration (server, model, paths, generation defaults, UI state)
ui/                # Static web UI (served as files, no build step)
  index.html       # Single-page app markup
  script.js        # All UI logic (vanilla JS, no framework)
  styles.css       # Light/dark theme styles
  presets.yaml     # User-defined generation presets
  vendor/          # Third-party JS (wavesurfer, etc.)
```

## Key Conventions

### Python
- **Logging**: Use `logging.getLogger(__name__)`. Never `print()`. Log format is configured centrally in `server.py`.
- **Config access**: Always go through `config_manager` (from `config.py`). Never read `config.yaml` directly at runtime. Use typed helpers: `config_manager.get_str()`, `get_int()`, `get_bool()`, `get_path()`, `get_float()`.
- **Error handling**: Raise `HTTPException` with descriptive `detail` strings in API routes. Catch and log exceptions with `exc_info=True` for server errors.
- **Type hints**: Use them on all function signatures. Pydantic models in `models.py` for API contracts.
- **File header**: Each `.py` file starts with a `# File: <name>` comment block describing its purpose.

### Configuration (`config.yaml`)
- Managed by `config_manager` singleton in `config.py`.
- `update_and_save(partial_dict)` does deep-merge — partial updates are safe.
- `reset_and_save()` restores hardcoded defaults from `DEFAULT_CONFIG` in `config.py`.
- Changes to `server`, `tts_engine`, `paths`, or `model` sections require a server restart.
- `ui_state` is written by the UI via `/save_settings` (debounced) to persist user preferences.
- To add a new config option: add it to `DEFAULT_CONFIG` in `config.py` AND to `config.yaml`.

### API Endpoints
| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/tts` | POST | Primary TTS generation (custom params) |
| `/v1/audio/speech` | POST | OpenAI-compatible TTS endpoint |
| `/api/ui/initial-data` | GET | Bundled UI bootstrap data (config, model info, voices, presets) |
| `/api/model-info` | GET | Currently loaded model details |
| `/api/model-registry` | GET | All available models |
| `/api/model-status` | GET | Model download/load progress (for polling) |
| `/save_settings` | POST | Save partial config (deep merge) |
| `/reset_settings` | POST | Reset config to defaults |
| `/restart_server` | POST | Async model hot-swap |
| `/api/cancel-loading` | POST | Cancel in-progress model load |
| `/api/unload` | POST | Unload model, free resources |

### Web UI
- **No build step**: Plain HTML/CSS/JS served as static files. Edit and refresh the browser.
- **No frameworks**: Vanilla JS in `script.js`. DOM refs cached at top of file.
- **API base**: `API_BASE_URL` constant in `script.js` (empty string = same origin).
- **State persistence**: UI state (theme, last text, voice, autoplay) saved to server via `/save_settings` under `ui_state` key. Generation history stored in browser `localStorage` (`kitten_tts_generation_history`, max 50 entries).
- **Audio playback**: Uses WaveSurfer.js from `ui/vendor/`.
- **Theme**: Dark/light toggle. CSS uses `.dark` class on `<body>` for dark mode variants.
- **Screens**: Main generator screen (`#main-screen`) and Setup screen (`#setup-screen`) toggled via nav buttons.

### Model System (`engine.py`)
- `MODEL_REGISTRY` dict maps selector names (e.g., `kitten-nano-0.1`) to HuggingFace repo IDs, voice lists, and metadata.
- Voices use named aliases (e.g., "Bruno") that map to internal keys (e.g., `expr-voice-5-m`) via per-model alias maps.
- Hot-swap flow: `/restart_server` → `engine.reload_model_async()` → UI polls `/api/model-status`.
- `engine.MODEL_LOADED` global flag guards TTS requests (returns 503 if false).
- Device selection: `auto` (CUDA if available, else CPU), `cuda`, or `cpu` from `tts_engine.device`.

### Audio Pipeline
- Engine outputs float32 numpy arrays at native sample rate.
- `utils.py` handles: resampling (librosa), speed adjustment (pitch-preserving via torchaudio or basic), format encoding (WAV/MP3/Opus via PyDub/soundfile/lameenc), chunk concatenation with crossfade + 200ms silence.
- MP3 encoding: PyDub is tried first (requires system `lame` encoder); falls back to `lameenc` (pure-Python) if PyDub fails. `lameenc` is a required dependency.
- Output format and sample rate from `config.yaml` (`audio_output.format`, `audio_output.sample_rate`).

## Running the Server

```bash
# CPU
python server.py

# CUDA (Windows)
start-cuda.bat

# Or via uvicorn directly
uvicorn server:app --host 0.0.0.0 --port 8005
```

Default URL: `http://localhost:8005`

## Testing Changes

- **UI changes**: Edit files in `ui/`, refresh browser. No restart needed.
- **API/Python changes**: Restart server. Check `logs/tts_server.log` for errors.
- **Config changes**: Edit `config.yaml`, restart server. Or use `/save_settings` for runtime partial updates.
- **Verify API**: `curl -X POST http://localhost:8005/tts -H "Content-Type: application/json" -d '{"text":"Hello","voice":"Bruno"}' -o test.wav`

## Dependencies

- **Core**: fastapi, uvicorn, onnxruntime, numpy, soundfile, huggingface_hub
- **Phonemes**: phonemizer, misaki[en], espeakng_loader (requires system eSpeak NG)
- **Audio**: pydub, lameenc, librosa, torchaudio, torch, praat-parselmouth
- **Utils**: PyYAML, python-multipart, aiofiles, watchdog, requests, tqdm
- **GPU**: See `requirements-nvidia.txt` (onnxruntime-gpu, torch with CUDA). ONNX Runtime GPU also requires **cuDNN 9.x** and **CUDA 12.x** installed system-wide (see `DEVOPS.md` Section 2.3). Without cuDNN, the CUDA provider fails to load and the server falls back to CPU.

## Gotchas

- `espeakng_loader` can be problematic on Linux; the code bypasses it using system eSpeak NG where possible.
- `librosa` and `parselmouth` are optional imports in `utils.py` — code degrades gracefully if missing.
- Blob URLs in the UI are revoked on new audio load; history stores base64 data URLs instead.
- `config.yaml` `ui_state` is written by the browser, not by the agent — don't assume it reflects your changes.
- The `outputs/` directory is mounted as static files at `/outputs` for direct file access.
- Model files are cached in `model_cache/` (HuggingFace hub downloads).
- The KittenTTS model has a **512-token maximum sequence length**. Text chunks are limited to 400 characters to stay safely under this limit after phonemization. Long text is auto-split even when `split_text` is disabled.
- MP3 encoding requires either a system `lame` encoder or the `lameenc` Python package. `lameenc` is the fallback and is included in requirements.
- ONNX Runtime CUDA provider warnings (Memcpy nodes, ScatterND) are informational, not errors — the model runs correctly on CUDA.

## File Editing Notes

- `script.js` is large (~1200 lines). Use targeted line-range reads, not full-file reads.
- `edit_file` uses fuzzy matching on large files — re-read edited regions to verify correctness.
- CSS has both light and dark variants for most interactive elements — check for `.dark` selectors when adding new UI components.
