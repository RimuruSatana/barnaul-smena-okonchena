@echo off
cd /d "%~dp0"
if exist "%~dp0..\Godot_v4.7.2-stable_win64.exe" (
    "%~dp0..\Godot_v4.7.2-stable_win64.exe" --path .
) else if exist "C:\Users\stepa\Desktop\godot\Godot_v4.7.2-stable_win64.exe" (
    "C:\Users\stepa\Desktop\godot\Godot_v4.7.2-stable_win64.exe" --path .
) else (
    echo Godot_v4.7.2-stable_win64.exe not found!
    pause
    exit /b 1
)
if errorlevel 1 pause
