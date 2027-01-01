@echo off
setlocal EnableExtensions

set "SCRIPT_DIR=%~dp0"
set "TARGET=%SCRIPT_DIR%..\python\examples\openai_llm_bot.py"

if not exist "%TARGET%" (
    echo [ERROR] Could not find openai_llm_bot.py at:
    echo   %TARGET%
    pause
    exit /b 1
)

set "PY_KIND="
where py >nul 2>&1
if %ERRORLEVEL%==0 (
    py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>&1
    if %ERRORLEVEL%==0 set "PY_KIND=py3"
)
if "%PY_KIND%"=="" (
    where python >nul 2>&1
    if %ERRORLEVEL%==0 (
        python -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>&1
        if %ERRORLEVEL%==0 set "PY_KIND=python"
    )
)
if "%PY_KIND%"=="" (
    echo [ERROR] Python 3.10 or newer was not found on PATH.
    echo Please install Python 3.10+ from https://www.python.org/downloads/
    echo and make sure "Add Python to PATH" is checked.
    pause
    exit /b 1
)

echo ========================================================
echo YomiGeminekoAgentBridge - OpenAI-Compatible LLM Bot
echo ========================================================
echo Example base URLs:
echo   OpenAI   : https://api.openai.com/v1
echo   DeepSeek : https://api.deepseek.com/v1
echo   Ollama   : http://127.0.0.1:11434/v1  ^(API key optional^)
echo.

if not defined OPENAI_BASE_URL (
    set /p "OPENAI_BASE_URL=OPENAI_BASE_URL [https://api.openai.com/v1]: "
)
if "%OPENAI_BASE_URL%"=="" set "OPENAI_BASE_URL=https://api.openai.com/v1"

if not defined OPENAI_MODEL (
    set /p "OPENAI_MODEL=OPENAI_MODEL [gpt-4o-mini]: "
)
if "%OPENAI_MODEL%"=="" set "OPENAI_MODEL=gpt-4o-mini"

if not defined OPENAI_API_KEY (
    set /p "OPENAI_API_KEY=OPENAI_API_KEY (optional for Ollama/local, not saved to disk): "
)

if not defined YOMIH_SIDE (
    set /p "YOMIH_SIDE=Side (p2 / p1 / both) [p2]: "
)
if "%YOMIH_SIDE%"=="" set "YOMIH_SIDE=p2"

if not defined YOMIH_PORT (
    set /p "YOMIH_PORT=Port [18765]: "
)
if "%YOMIH_PORT%"=="" set "YOMIH_PORT=18765"

echo.
echo Starting LLM bot:
echo   Endpoint : %OPENAI_BASE_URL%
echo   Model    : %OPENAI_MODEL%
echo   Bridge   : ws://127.0.0.1:%YOMIH_PORT% (side=%YOMIH_SIDE%)
echo.

if "%PY_KIND%"=="py3" (
    py -3 -X utf8 -u "%TARGET%" --port "%YOMIH_PORT%" --side "%YOMIH_SIDE%" %*
) else (
    python -X utf8 -u "%TARGET%" --port "%YOMIH_PORT%" --side "%YOMIH_SIDE%" %*
)
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
