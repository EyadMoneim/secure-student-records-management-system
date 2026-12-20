@echo off
setlocal
cd /d "%~dp0"

set "SRMS_SERVER=.\SQLEXPRESS"
set "SRMS_DRIVER=ODBC Driver 17 for SQL Server"
set "SRMS_DATABASE=SRMS"

rem شغل خدمة SQL Express لو واقفة (محتاج صلاحية Administrator لو كانت مطفية)
sc query MSSQL$SQLEXPRESS | find "RUNNING" >nul
if errorlevel 1 net start MSSQL$SQLEXPRESS >nul 2>&1

set "PY_EXE=%~dp0.venv\Scripts\python.exe"
if not exist "%PY_EXE%" set "PY_EXE=%~dp0SRMS_Design_Client\.venv\Scripts\python.exe"

"%PY_EXE%" "%~dp0SRMS_Design_Client\preview.py"
if errorlevel 1 pause
endlocal