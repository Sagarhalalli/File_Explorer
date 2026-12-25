@echo off
setlocal
echo Starting File Explorer backend...
python -u "%~dp0backend\server.py" %*
