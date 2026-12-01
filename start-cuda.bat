@echo off
title Kitten-TTS-Server (CUDA)
cd /d "%~dp0"

echo ============================================
echo   Kitten-TTS-Server - Starting (CUDA)
echo ============================================
echo.

REM Activate virtual environment
call .venv\Scripts\activate.bat
if errorlevel 1 (
    echo [ERROR] Failed to activate virtual environment.
    pause
    exit /b 1
)

REM Configure for CUDA (3090)
powershell -NoProfile -Command "(Get-Content config.yaml -Raw) -replace 'device:\s*cpu', 'device: cuda' | Set-Content config.yaml -NoNewline"

REM Show server URLs
echo Server will be available at:
echo   Web UI:     http://localhost:8005
echo   API Docs:   http://localhost:8005/docs
echo   TTS API:    http://localhost:8005/tts
echo   OpenAI API: http://localhost:8005/v1/audio/speech
echo.
echo Press Ctrl+C to stop the server.
echo ============================================
echo.

REM Start the server
python server.py
pause
