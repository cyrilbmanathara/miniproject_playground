@echo off
setlocal
cd /d "%~dp0"
title Book RAG Chat

echo ==========================================
echo   Book RAG Chat - launcher
echo ==========================================

where python >nul 2>nul
if errorlevel 1 (
  echo Python was not found. Install Python 3.10+ from python.org and tick "Add Python to PATH".
  goto :error
)

if not exist venv (
  echo [1/3] Creating virtual environment...
  python -m venv venv
  if errorlevel 1 goto :error
)

call venv\Scripts\activate.bat

if not exist venv\.deps_installed (
  echo [2/3] Installing dependencies. First run only, this can take several minutes...
  python -m pip install --upgrade pip
  python -m pip install -r requirements.txt
  if errorlevel 1 goto :error
  echo done> venv\.deps_installed
)

if not exist .env (
  echo [3/3] Creating .env from .env.example...
  copy .env.example .env >nul
  echo Open .env to add an API key if you want the cloud backend.
)

echo.
echo Starting the app. If Streamlit asks for an email, just press Enter.
echo Close this window or press Ctrl+C to stop.
echo.
python -m streamlit run app.py
goto :end

:error
echo.
echo Something went wrong. Read the messages above.

:end
pause
