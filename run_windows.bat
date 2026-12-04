@echo off
setlocal
cd /d "%~dp0"

echo [1/2] Checking Cogni Backend on port 8001...
powershell -NoProfile -Command "try { $r = Invoke-RestMethod -Uri 'http://127.0.0.1:8001/' -TimeoutSec 2; exit 0 } catch { exit 1 }"
if %errorlevel% neq 0 (
    echo Starting Cogni FastAPI Backend in background window...
    start "Cogni Backend (Port 8001)" /min cmd /k "cd /d \"%~dp0backend\" && .\rag_venv\Scripts\python.exe -m uvicorn main:app --host 127.0.0.1 --port 8001"
    echo Waiting for backend to become ready...
    powershell -NoProfile -Command "for ($i=0; $i -lt 25; $i++) { try { $r = Invoke-RestMethod -Uri 'http://127.0.0.1:8001/' -TimeoutSec 2; Write-Host 'Backend is ONLINE!'; exit 0 } catch { Start-Sleep -Milliseconds 600 } }; Write-Host 'Backend still warming up, launching Windows app anyway...'"
) else (
    echo Backend is already ONLINE at http://127.0.0.1:8001
)

echo [2/2] Starting Cogni on Windows Desktop...
flutter run -d windows
