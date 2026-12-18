@echo off
setlocal
cd /d "%~dp0"
if exist ".local-ner\runtime\Scripts\python.exe" (
  ".local-ner\runtime\Scripts\python.exe" start.py
) else (
  where py >nul 2>&1
  if errorlevel 1 (
    python start.py
  ) else (
    py -3.12 start.py
  )
)
if errorlevel 1 (
 echo Check the instructions in START-HERE.txt. Use Python 3.12 x64.
 pause
)
