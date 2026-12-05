@echo off
chcp 65001 >nul
set PYTHONUTF8=1
cd /d "%~dp0"
where py >nul 2>nul && (py -3 import_caixm_to_aizg.py & goto :end)
where python >nul 2>nul && (python import_caixm_to_aizg.py & goto :end)
echo Python not found. Please install Python 3 from python.org
pause
:end
