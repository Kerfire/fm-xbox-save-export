@echo off
rem Double-click launcher. Runs the script next to this file; it only reads your Xbox saves.
rem Full path to Windows PowerShell so a file named "powershell" in this folder can never be run instead.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Export-FMXboxSave.ps1" -Pause %*
