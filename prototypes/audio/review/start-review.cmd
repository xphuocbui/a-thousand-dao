@echo off
rem Starts the music review page and opens it in the default browser.
rem Needs Python on PATH. Close this window (or press Ctrl+C) to stop the server.
cd /d "%~dp0"
python -I serve.py --open
if errorlevel 1 pause
