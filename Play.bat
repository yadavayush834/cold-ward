@echo off
rem Starts Cold Ward. The game engine lives in the godot-engine folder next to this one.
start "" "%~dp0..\godot-engine\bin\Godot_v4.8-stable_win64.exe" --path "%~dp0." %*
