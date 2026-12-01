@echo off
title College Bus Fuel Management - Flutter Web Portal (Port 3000)
echo ======================================================================
echo  Starting GM University Flutter Web Portal (Dart Static Server :3000)
echo ======================================================================
cd /d "%~dp0dart_backend"

where dart >nul 2>nul
if %errorlevel% neq 0 (
    echo [ERROR] Dart SDK not found in system PATH.
    pause
    exit /b 1
)

if not exist "..\flutter_web\build\web\index.html" (
    echo [INFO] Building Flutter Web release bundle...
    pushd ..\flutter_web
    call flutter build web --release
    popd
)

echo Starting Flutter Web portal on http://localhost:3000 ...
dart run bin/web_server.dart
if %errorlevel% neq 0 (
    echo [ERROR] Web portal server exited with error code %errorlevel%.
)
pause
