@echo off
title College Bus Fuel Management System - Dart Shelf Backend (Port 5000)
echo ======================================================================
echo  College Bus Fuel Management System - Dart Shelf Backend (Port 5000)
echo ======================================================================
echo  * Backend REST API: http://localhost:5000/api/
echo  * Health Check:     http://localhost:5000/api/health
echo ======================================================================
cd /d "%~dp0dart_backend"

where dart >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Dart SDK not found in system PATH.
    echo Please install Dart or Flutter SDK and add it to PATH.
    pause
    exit /b 1
)

echo Starting Dart Shelf backend service on port 5000...
dart run bin/server.dart
if %errorlevel% neq 0 (
    echo [ERROR] Backend service exited with error code %errorlevel%.
)
pause
