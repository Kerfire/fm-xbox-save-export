@echo off
rem Double-click launcher. Runs the script next to this file; it only reads your Xbox saves.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Export-FMXboxSave.ps1" -Pause %*
