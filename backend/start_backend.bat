@echo off
cd /d "%~dp0"
echo Starting Cogni RAG & ML Backend Server on http://0.0.0.0:8001 ...
echo.
echo For physical Android APK on same Wi-Fi/Hotspot, use one of these IPs with :8001:
powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { Write-Host ('  -> http://' + $_.IPAddress + ':8001') }"
echo.
.\rag_venv\Scripts\python.exe -m uvicorn main:app --host 0.0.0.0 --port 8001 --reload
pause
