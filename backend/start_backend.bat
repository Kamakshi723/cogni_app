@echo off
cd /d " \%~dp0\\
echo Starting Cogni RAG Backend Server on http://127.0.0.1:8001 ...
.\rag_venv\Scripts\python.exe -m uvicorn main:app --port 8001 --reload
pause
