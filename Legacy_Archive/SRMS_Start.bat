@echo off
setlocal EnableExtensions
REM =========================================================================
REM  SRMS_Start.bat  -  portable launcher (works from any folder, any PC)
REM
REM  Usage:
REM    SRMS_Start.bat                -> SQL Server .\SQLEXPRESS (default)
REM    SRMS_Start.bat ".\SQL2022"    -> any other SQL Server instance
REM
REM  How it works:
REM    * finds the GUI exe relative to THIS file's own folder (%~dp0),
REM      so the package can be copied anywhere (C:\, D:\, F:\, USB...)
REM    * builds it with the .NET SDK if it has not been built yet
REM    * forwards the optional server argument through the SRMS_SERVER
REM      environment variable that Db.cs reads (no code changes needed)
REM =========================================================================

set "SCRIPT_DIR=%~dp0"
set "EXE="

REM ---- sanity: is this really the SRMS package folder? ---------------------
if not exist "%SCRIPT_DIR%SRMS_Gui" (
    echo [SRMS] ERROR: SRMS_Gui folder not found next to this bat file.
    echo        Keep SRMS_Start.bat inside the extracted SRMS package.
    pause
    exit /b 1
)

REM ---- 1) standard build output -------------------------------------------
if exist "%SCRIPT_DIR%SRMS_Gui\SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe" (
    set "EXE=%SCRIPT_DIR%SRMS_Gui\SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe"
)

REM ---- 2) fallback: search every bin folder under SRMS_Gui -----------------
if not defined EXE (
    for /r "%SCRIPT_DIR%SRMS_Gui\bin" %%F in (SRMS.Gui.exe) do if not defined EXE set "EXE=%%F"
)

REM ---- 3) not built yet: build it (needs the .NET 10 SDK) ------------------
if not defined EXE (
    echo [SRMS] Executable not found - building the project...
    where dotnet >nul 2>&1
    if errorlevel 1 (
        echo [SRMS] ERROR: .NET SDK not found. Install .NET 10 SDK first:
        echo        https://dotnet.microsoft.com/download
        pause
        exit /b 1
    )
    dotnet build "%SCRIPT_DIR%SRMS_Gui\SRMS.Phase2.Gui.sln" -v m
    if exist "%SCRIPT_DIR%SRMS_Gui\SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe" (
        set "EXE=%SCRIPT_DIR%SRMS_Gui\SRMS.Gui\bin\Debug\net10.0-windows\SRMS.Gui.exe"
    )
)

if not defined EXE (
    echo [SRMS] ERROR: build failed - SRMS.Gui.exe is still missing.
    pause
    exit /b 1
)

REM ---- 4) SQL Server: argument > existing SRMS_SERVER > default ------------
if not "%~1"=="" set "SRMS_SERVER=%~1"
if defined SRMS_SERVER (
    echo [SRMS] SQL Server : %SRMS_SERVER%
) else (
    echo [SRMS] SQL Server : .\SQLEXPRESS  [default]
)

echo [SRMS] GUI exe    : %EXE%
echo [SRMS] First time on this PC? Run SRMS_Database_Full.sql once in SSMS.
echo [SRMS] The app needs the .NET 10 Desktop Runtime if it was not built here.

REM ---- 5) launch -----------------------------------------------------------
start "" "%EXE%"
exit /b 0
