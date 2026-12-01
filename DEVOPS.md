# Kitten-TTS-Server — DevOps Guide

Setup, configuration, and operations for the Kitten-TTS-Server.

---

## 1. System Requirements

| Component | Minimum | Recommended |
|-----------|---------|-------------|
| OS | Windows 10/11, Linux (x86_64/ARM64) | Windows 11, Ubuntu 22.04+ |
| Python | 3.10 | 3.11–3.12 |
| RAM | 4 GB | 8 GB+ |
| Storage | 2 GB (models + deps) | 5 GB+ (multiple models) |
| GPU (optional) | — | NVIDIA with 8 GB+ VRAM (e.g. RTX 3090) |
| eSpeak NG | Required | 1.52+ |

---

## 2. Prerequisites

### 2.1 Python

Install Python 3.10+ from [python.org](https://www.python.org/downloads/). On Windows, check **"Add Python to PATH"** during installation.

### 2.2 eSpeak NG (Required)

The TTS engine depends on eSpeak NG for phoneme generation.

**Windows:**
1. Download `espeak-ng-X.XX-x64.msi` from [eSpeak NG releases](https://github.com/espeak-ng/espeak-ng/releases/latest)
2. Install with default settings
3. **Restart your terminal** so the `PATH` update takes effect

**Linux:**
```bash
sudo apt update && sudo apt install -y espeak-ng
```

### 2.3 NVIDIA GPU Drivers (CUDA only)

For GPU acceleration on Windows/Linux:
1. Install the latest NVIDIA driver from [nvidia.com/drivers](https://www.nvidia.com/drivers)
2. Verify with `nvidia-smi`
3. Install **cuDNN 9.x** (required by ONNX Runtime GPU):
   - Download from [NVIDIA cuDNN](https://developer.nvidia.com/cudnn/downloads) (requires free NVIDIA developer account)
   - **Windows:** Extract and copy `cudnn64_9.dll` from `bin/x64/` to a directory on your system `PATH` (e.g., `C:\Windows\System32` or alongside your Python installation)
   - **Linux:** Copy `libcudnn.so.9*` files from `lib/x64/` to `/usr/lib/x86_64-linux-gnu/` and run `sudo ldconfig`
   - **Docker:** The NVIDIA CUDA container images include cuDNN by default
   - Verify cuDNN is on your `PATH` before starting the server; ONNX Runtime will fail to load the CUDA provider without it (error: `cudnn64_9.dll` missing)

---

## 3. Installation

### 3.1 Clone the Repository

```bash
git clone https://github.com/devnen/Kitten-TTS-Server.git
cd Kitten-TTS-Server
```

### 3.2 Create Virtual Environment

**Windows (PowerShell):**
```powershell
python -m venv .venv
.\.venv\Scripts\activate
```

**Linux:**
```bash
python3 -m venv .venv
source .venv/bin/activate
```

### 3.3 Install Dependencies

**CPU-only:**
```bash
pip install --upgrade pip
pip install -r requirements.txt
```

**NVIDIA GPU (CUDA):**
```bash
pip install --upgrade pip
pip install onnxruntime-gpu
pip install torch torchaudio --index-url https://download.pytorch.org/whl/cu121
pip install -r requirements-nvidia.txt
```

> **Note:** ONNX Runtime GPU also requires **cuDNN 9.x** and **CUDA 12.x** to be installed system-wide (see Section 2.3). Without cuDNN, the CUDA provider will fail to load and the server will fall back to CPU.

**Verify GPU detection:**
```bash
python -c "import torch; print(f'CUDA: {torch.cuda.is_available()}'); print(f'Device: {torch.cuda.get_device_name(0) if torch.cuda.is_available() else None}')"
```

### 3.4 Upgrade CPU → GPU (if needed)

```bash
pip uninstall onnxruntime torch torchaudio -y
pip install onnxruntime-gpu
pip install torch torchaudio --index-url https://download.pytorch.org/whl/cu121
pip install -r requirements-nvidia.txt
```

---

## 4. Configuration

All settings live in `config.yaml`. Key sections:

```yaml
server:
  host: 0.0.0.0          # Bind address (0.0.0.0 = all interfaces)
  port: 8005             # HTTP port
  use_auth: false        # Enable HTTP basic auth
  auth_username: user
  auth_password: password
  log_file_path: logs\tts_server.log
  log_file_max_size_mb: 10
  log_file_backup_count: 5

model:
  repo_id: kitten-nano-0.8-fp32   # Default Hugging Face model

tts_engine:
  device: cpu           # "cpu", "cuda", "gpu", or "auto"

paths:
  model_cache: model_cache
  output: outputs

generation_defaults:
  speed: 1.1
  language: en

audio_output:
  format: wav           # Default output format
  sample_rate: 24000
```

### 4.1 GPU Configuration

Set the device for CUDA:
```yaml
tts_engine:
  device: cuda
```

### 4.2 Authentication

Enable basic auth for network exposure:
```yaml
server:
  use_auth: true
  auth_username: admin
  auth_password: your-strong-password
```

### 4.3 Logging

Logs rotate automatically. Default location: `logs/tts_server.log` (10 MB max, 5 backups).

---

## 5. Running the Server

### 5.1 Direct Execution

**Windows:**
```powershell
.\.venv\Scripts\activate
python server.py
```

**Linux:**
```bash
source .venv/bin/activate
python server.py
```

**First run:** The default model (~25 MB) downloads automatically from Hugging Face.

**Stop:** `Ctrl+C`

### 5.2 Batch File (Windows, CUDA)

Use `start-cuda.bat` for a one-click CUDA startup that auto-configures the device and displays URLs:

```
start-cuda.bat
```

### 5.3 Docker

**NVIDIA GPU (default):**
```bash
docker compose up -d
```

**CPU-only:**
```bash
docker compose -f docker-compose-cpu.yml up -d
```

**Verify GPU access in container:**
```bash
docker compose exec kitten-tts-server nvidia-smi
```

**Stop:**
```bash
docker compose down
```

**Persistent data (Docker):**
- `./config.yaml` — configuration
- `./outputs/` — generated audio
- `./logs/` — server logs
- `hf_cache` (named volume) — model cache

### 5.4 Raspberry Pi 5 (CPU-only)

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y espeak-ng libsndfile1 ffmpeg python3-pip python3-venv git
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python server.py
```

> **Note:** ARM64 compilation of audio libraries may take 15–30 minutes.

---

## 6. Access Points

| Resource | URL |
|----------|-----|
| Web UI | `http://localhost:8005` |
| API Docs (Swagger) | `http://localhost:8005/docs` |
| Primary TTS API | `POST http://localhost:8005/tts` |
| OpenAI-compatible API | `POST http://localhost:8005/v1/audio/speech` |
| Model info | `GET http://localhost:8005/api/model-info` |
| Model registry | `GET http://localhost:8005/api/model-registry` |
| Model status | `GET http://localhost:8005/api/model-status` |
| Restart server | `POST http://localhost:8005/restart_server` |
| Cancel loading | `POST http://localhost:8005/api/cancel-loading` |

### 6.1 Primary TTS Endpoint

```bash
curl -X POST http://localhost:8005/tts \
  -H "Content-Type: application/json" \
  -d '{
    "text": "Hello from KittenTTS!",
    "voice": "Reed",
    "speed": 1.0,
    "output_format": "mp3",
    "split_text": true,
    "chunk_size": 300
  }' \
  -o output.mp3
```

### 6.2 OpenAI-Compatible Endpoint

```bash
curl -X POST http://localhost:8005/v1/audio/speech \
  -H "Content-Type: application/json" \
  -d '{
    "model": "kitten-tts",
    "input": "This is an OpenAI-compatible request.",
    "voice": "Ivy",
    "response_format": "wav",
    "speed": 0.9
  }' \
  -o output.wav
```

---

## 7. Model Management

- **Default model:** `kitten-nano-0.8-fp32` (~25 MB), auto-downloaded on first run
- **Switch models:** Via Web UI dropdown → "Apply & Restart", or update `model.repo_id` in `config.yaml`
- **Model cache:** Stored in `model_cache/` (local) or `hf_cache` volume (Docker)
- **Cancel download:** `POST /api/cancel-loading`

---

## 8. Troubleshooting

| Symptom | Fix |
|---------|-----|
| `CUDA available: False` | Reinstall GPU deps (Section 3.4); verify `nvidia-smi` works |
| `cudnn64_9.dll` missing / CUDA provider fails | Install cuDNN 9.x and ensure its `bin` directory is on `PATH` (Section 2.3). ONNX Runtime GPU requires cuDNN 9.* and CUDA 12.* |
| ONNX Runtime CUDA warnings (Memcpy nodes, ScatterND) | Informational only — the model runs correctly on CUDA. These warnings can be suppressed with `session_options.log_severity_level=1` |
| Port 8005 in use | Change `server.port` in `config.yaml` |
| Model fails to load | Check `logs/tts_server.log`; delete `model_cache/` and restart |
| eSpeak NG not found | Reinstall eSpeak NG; restart terminal |
| Slow generation on CPU | Switch to GPU or use a smaller model |
| Docker GPU error | Ensure NVIDIA Container Toolkit is installed; try `runtime: nvidia` fallback |
| `pip install` hangs (ARM) | Normal — audio libs compile from source (15–30 min) |

### 8.1 Logs

```bash
# Windows
type logs\tts_server.log

# Linux
tail -f logs/tts_server.log
```

---

## 9. Security Notes

- **Default:** No authentication (`use_auth: false`). Safe for localhost only.
- **Network exposure:** Enable `use_auth: true` with a strong password before exposing beyond localhost.
- **Bind address:** `0.0.0.0` accepts connections from all interfaces. Use `127.0.0.1` for local-only access.

---

## 10. Directory Structure

```
Kitten-TTS-Server/
├── server.py              # FastAPI application entry point
├── engine.py              # TTS engine interface
├── models.py              # Pydantic request/response models
├── config.py              # Configuration manager
├── utils.py               # Audio utilities
├── config.yaml            # Server configuration
├── requirements.txt       # CPU dependencies
├── requirements-nvidia.txt# GPU dependencies
├── start-cuda.bat         # Windows CUDA startup script
├── Dockerfile             # Docker build (GPU)
├── docker-compose.yml     # Docker Compose (GPU)
├── docker-compose-cpu.yml # Docker Compose (CPU)
├── ui/                    # Web UI (static)
├── static/                # Static assets
├── model_cache/           # Downloaded models (auto-created)
├── outputs/               # Generated audio (auto-created)
└── logs/                  # Server logs (auto-created)
```
