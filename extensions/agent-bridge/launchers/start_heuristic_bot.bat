@echo off
setlocal EnableExtensions

set "SCRIPT_DIR=%~dp0"
set "TARGET=%SCRIPT_DIR%..\python\examples\heuristic_bot.py"

if not exist "%TARGET%" (
    echo [ERROR] Could not find heuristic_bot.py at:
    echo   %TARGET%
    pause
    exit /b 1
)

where py >nul 2>&1
if %ERRORLEVEL%==0 (
    py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>&1
    if %ERRORLEVEL%==0 (
        echo Starting heuristic bot with py -3 on ws://127.0.0.1:18765 ^(side=p2^)...
        py -3 -X utf8 -u "%TARGET%" --port 18765 --side p2 %*
        set "RC=%ERRORLEVEL%"
        if not "%RC%"=="0" pause
        exit /b %RC%
    )
)

where python >nul 2>&1
if %ERRORLEVEL%==0 (
    python -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>&1
    if %ERRORLEVEL%==0 (
        echo Starting heuristic bot with python on ws://127.0.0.1:18765 ^(side=p2^)...
        python -X utf8 -u "%TARGET%" --port 18765 --side p2 %*
        set "RC=%ERRORLEVEL%"
        if not "%RC%"=="0" pause
        exit /b %RC%
    )
)

echo [ERROR] Python 3.10 or newer was not found on PATH.
echo Please install Python 3.10+ from https://www.python.org/downloads/
echo and make sure "Add Python to PATH" is checked.
pause
exit /b 1
