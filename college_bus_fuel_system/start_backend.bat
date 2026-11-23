@echo off
title GM University - Fleet & Fuel Management (Unified Port 5000)
echo ======================================================================
echo  GM University - Bus Fleet & Fuel Portal (All-In-One Port 5000)
echo ======================================================================
echo  * Admin / VC Web Portal: http://localhost:5000/
echo  * Driver Mobile Web App: http://localhost:5000/driver/
echo  * Backend REST API:      http://localhost:5000/api/
echo ======================================================================
cd /d "%~dp0backend"
if exist "venv\Scripts\activate.bat" (
    call "venv\Scripts\activate.bat"
) else (
    echo [!] Virtual environment not found. Please run: python -m venv venv and pip install -r requirements.txt
    pause
    exit /b 1
)
python run.py
if %errorlevel% neq 0 (
    echo [ERROR] Backend service exited with error code %errorlevel%.
)
pause
