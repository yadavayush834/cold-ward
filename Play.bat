@echo off
rem Starts Cold Ward. The game engine lives in the godot-engine folder next to this one.
setlocal
set "GODOT=%~dp0..\godot-engine\bin\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" (
  echo Cannot find the game engine at
  echo   %GODOT%
  pause
  exit /b 1
)
if not exist "%~dp0.godot\imported" (
  echo First start: preparing pictures and sounds. This happens once and takes a few minutes.
  start "" /wait "%GODOT%" --headless --path "%~dp0." --import
)
start "" "%GODOT%" --path "%~dp0." %*
