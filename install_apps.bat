@echo off
chcp 65001 >nul
setlocal EnableExtensions DisableDelayedExpansion
title Installing apps via winget

set "ROOT=%~dp0"
set "SOURCE_DIR=%ROOT%source"
set "EXE_DIR=%SOURCE_DIR%\exe"
set "LOG_DIR=%ROOT%logs"

if not defined REPO_FILE (
    if exist "%SOURCE_DIR%\repositories_2612.txt" (
        set "REPO_FILE=%SOURCE_DIR%\repositories_2612.txt"
    ) else (
        set "REPO_FILE=%SOURCE_DIR%\repositories.txt"
    )
)
if not defined ACCEPT_SOURCE_AGREEMENTS set "ACCEPT_SOURCE_AGREEMENTS=1"

set "WINGET_SOURCE_AGREE="
set "WINGET_PKG_AGREE="
if "%ACCEPT_SOURCE_AGREEMENTS%"=="1" (
    set "WINGET_SOURCE_AGREE=--accept-source-agreements"
    set "WINGET_PKG_AGREE=--accept-package-agreements"
)

set "TG_DIR=%ProgramFiles%\TgWsProxy"
set "TG_EXE=%TG_DIR%\TgWsProxy_windows_7_64bit.exe"
set "TG_SRC=%EXE_DIR%\TgWsProxy_windows_7_64bit.exe"
set "TG_TASK=TgWsProxy"

if not exist "%LOG_DIR%" mkdir "%LOG_DIR%"
forfiles /p "%LOG_DIR%" /m install_*.log /d -30 /c "cmd /c del @path" >nul 2>&1

for /f "tokens=1-4 delims=/:. " %%a in ("%date% %time%") do set "STAMP=%%d%%b%%c_%%a"
if "%STAMP%"=="" set "STAMP=%RANDOM%"
set "LOG_FILE=%LOG_DIR%\install_%STAMP%.log"

> "%LOG_FILE%" echo ============================================================
>> "%LOG_FILE%" echo   install session started at %date% %time%
>> "%LOG_FILE%" echo   Repository: %REPO_FILE%
>> "%LOG_FILE%" echo   Manager: winget (winget + msstore by item source)
>> "%LOG_FILE%" echo ============================================================

echo [INFO] Log file: %LOG_FILE%
echo [INFO] Repository: %REPO_FILE%
echo [INFO] ACCEPT_SOURCE_AGREEMENTS: %ACCEPT_SOURCE_AGREEMENTS%

net session >nul 2>&1
if errorlevel 1 (
    echo [WARN] Not running as Administrator.
    echo [WARN] Not running as Administrator >> "%LOG_FILE%"
)

if not exist "%REPO_FILE%" (
    echo [ERROR] Repository file not found: %REPO_FILE%
    echo [ERROR] Repository file not found >> "%LOG_FILE%"
    echo [BAT_DONE] rc=2
    if not defined REPO_FILE pause
    exit /b 2
)

winget --version >nul 2>&1
if errorlevel 1 (
    echo [ERROR] winget not found or not in PATH.
    echo [ERROR] winget not found >> "%LOG_FILE%"
    echo [BAT_DONE] rc=2
    if not defined REPO_FILE pause
    exit /b 2
)

set /a CNT_OK=0
set /a CNT_SKIP=0
set /a CNT_FAIL=0
set /a CNT_TOTAL=0
set "FAILED_LIST="
set "TG_FOUND=0"

echo ===================================================
echo   Installing apps via winget (from repository)
echo ===================================================
echo.

for /f "usebackq tokens=1,2,3 delims=| eol=#" %%A in ("%REPO_FILE%") do (
    set "P1=%%~A"
    set "P2=%%~B"
    set "P3=%%~C"

    if defined P1 call :TrimSpaces P1
    if defined P2 call :TrimSpaces P2
    if defined P3 call :TrimSpaces P3

    setlocal EnableDelayedExpansion
    if defined P1 (
        for /f "tokens=1,2,3 delims=|" %%X in ("!P1!|!P2!|!P3!") do (
            endlocal
            call :HandleItem "%%~X" "%%~Y" "%%~Z"
        )
    ) else (
        endlocal
    )
)
goto :after_loop

:TrimSpaces
    setlocal EnableDelayedExpansion
    set "VAL=!%~1!"
    for /f "tokens=* delims= " %%S in ("!VAL!") do set "VAL=%%S"
    :TrimTrail
    if defined VAL if "!VAL:~-1!"==" " set "VAL=!VAL:~0,-1!" & goto :TrimTrail
    endlocal & set "%~1=%VAL%"
    exit /b 0

:HandleItem
    setlocal EnableDelayedExpansion
    set "APP_ID=%~1"
    set "P2=%~2"
    set "P3=%~3"
    set "APP_SRC=winget"
    set "APP_NAME=%APP_ID%"

    if defined P3 (
        if /i "!P2!"=="msstore" set "APP_SRC=msstore"
        set "APP_NAME=!P3!"
    ) else if defined P2 (
        if /i "!P2!"=="msstore" (
            set "APP_SRC=msstore"
        ) else if /i not "!P2!"=="winget" (
            set "APP_NAME=!P2!"
        )
    )

    set /a "NEW_TOTAL=%CNT_TOTAL%+1"
    echo ---------------------------------------------------
    echo [INSTALL] !APP_ID! [!APP_SRC!]
    echo ---------------------------------------------------
    echo [INSTALL] !APP_ID! [!APP_SRC!] >> "%LOG_FILE%"

    set "NEW_TG=%TG_FOUND%"
    echo !APP_ID! | findstr /i "telegram" >nul 2>&1
    if not errorlevel 1 set "NEW_TG=1"

    set "FOUND=0"
    for /f "delims=" %%O in ('winget list --id "!APP_ID!" --source "!APP_SRC!" %WINGET_SOURCE_AGREE% --disable-interactivity 2^>nul') do (
        echo %%O | findstr /i /c:"!APP_ID!" >nul 2>&1
        if not errorlevel 1 set "FOUND=1"
    )

    if "!FOUND!"=="1" (
        echo [SKIP] !APP_ID! already installed.
        echo [SKIP] !APP_ID! [!APP_SRC!] >> "%LOG_FILE%"
        set /a "NEW_SKIP=%CNT_SKIP%+1"
        for /f "delims=" %%R in ("!NEW_TOTAL!|!CNT_OK!|!NEW_SKIP!|%CNT_FAIL%|!NEW_TG!|%FAILED_LIST%") do (
            endlocal
            for /f "tokens=1-6 delims=|" %%a in ("%%R") do (
                set "CNT_TOTAL=%%a"
                set "CNT_OK=%%b"
                set "CNT_SKIP=%%c"
                set "CNT_FAIL=%%d"
                set "TG_FOUND=%%e"
                set "FAILED_LIST=%%f"
            )
        )
        exit /b 0
    )

    winget install --id "!APP_ID!" --source "!APP_SRC!" --silent %WINGET_PKG_AGREE% %WINGET_SOURCE_AGREE% --disable-interactivity >> "%LOG_FILE%" 2>&1
    if not errorlevel 1 (
        echo [OK] !APP_ID! installed.
        echo [OK] !APP_ID! [!APP_SRC!] >> "%LOG_FILE%"
        set /a "NEW_OK=%CNT_OK%+1"
        for /f "delims=" %%R in ("!NEW_TOTAL!|!NEW_OK!|%CNT_SKIP%|%CNT_FAIL%|!NEW_TG!|%FAILED_LIST%") do (
            endlocal
            for /f "tokens=1-6 delims=|" %%a in ("%%R") do (
                set "CNT_TOTAL=%%a"
                set "CNT_OK=%%b"
                set "CNT_SKIP=%%c"
                set "CNT_FAIL=%%d"
                set "TG_FOUND=%%e"
                set "FAILED_LIST=%%f"
            )
        )
        exit /b 0
    )

    winget list --id "!APP_ID!" --source "!APP_SRC!" %WINGET_SOURCE_AGREE% --disable-interactivity >nul 2>&1
    if not errorlevel 1 (
        echo [SKIP] !APP_ID! already installed ^(!APP_SRC!, verified^).
        echo [SKIP] !APP_ID! [!APP_SRC!] >> "%LOG_FILE%"
        set /a "NEW_SKIP=%CNT_SKIP%+1"
        for /f "delims=" %%R in ("!NEW_TOTAL!|%CNT_OK%|!NEW_SKIP!|%CNT_FAIL%|!NEW_TG!|%FAILED_LIST%") do (
            endlocal
            for /f "tokens=1-6 delims=|" %%a in ("%%R") do (
                set "CNT_TOTAL=%%a"
                set "CNT_OK=%%b"
                set "CNT_SKIP=%%c"
                set "CNT_FAIL=%%d"
                set "TG_FOUND=%%e"
                set "FAILED_LIST=%%f"
            )
        )
        exit /b 0
    )

    echo [WARN] Failed to install !APP_ID! ^(!APP_SRC!^).
    echo [FAIL] !APP_ID! [!APP_SRC!] >> "%LOG_FILE%"
    set /a "NEW_FAIL=%CNT_FAIL%+1"
    if defined FAILED_LIST (
        set "NEW_FAILED=%FAILED_LIST% !APP_ID!"
    ) else (
        set "NEW_FAILED=!APP_ID!"
    )
    for /f "delims=" %%R in ("!NEW_TOTAL!|%CNT_OK%|%CNT_SKIP%|!NEW_FAIL!|!NEW_TG!|!NEW_FAILED!") do (
        endlocal
        for /f "tokens=1-6 delims=|" %%a in ("%%R") do (
            set "CNT_TOTAL=%%a"
            set "CNT_OK=%%b"
            set "CNT_SKIP=%%c"
            set "CNT_FAIL=%%d"
            set "TG_FOUND=%%e"
            set "FAILED_LIST=%%f"
        )
    )
    exit /b 1

:after_loop

echo ===================================================
echo   SUMMARY
echo ===================================================
echo   Total     : %CNT_TOTAL%
echo   Installed : %CNT_OK%
echo   Skipped   : %CNT_SKIP%
echo   Failed    : %CNT_FAIL%
if defined FAILED_LIST echo   Failed list: %FAILED_LIST%
echo   Log file  : %LOG_FILE%
echo ===================================================
echo.

>> "%LOG_FILE%" echo ===================================================
>> "%LOG_FILE%" echo   SUMMARY
>> "%LOG_FILE%" echo   Total     : %CNT_TOTAL%
>> "%LOG_FILE%" echo   Installed : %CNT_OK%
>> "%LOG_FILE%" echo   Skipped   : %CNT_SKIP%
>> "%LOG_FILE%" echo   Failed    : %CNT_FAIL%
if defined FAILED_LIST >> "%LOG_FILE%" echo   Failed list: %FAILED_LIST%
>> "%LOG_FILE%" echo ===================================================
>> "%LOG_FILE%" echo   Session ended at %date% %time%

if "%TG_FOUND%"=="0" goto :tg_done
echo.
echo ===================================================
echo   TgWsProxy setup
echo ===================================================

if not exist "%TG_SRC%" (
    echo [WARN] Source file not found: %TG_SRC%
    echo [WARN] Source file not found: %TG_SRC% >> "%LOG_FILE%"
    goto :tg_done
)

if not exist "%TG_DIR%" mkdir "%TG_DIR%"

taskkill /f /im TgWsProxy_windows_7_64bit.exe >nul 2>&1
ping -n 2 127.0.0.1 >nul

copy /y "%TG_SRC%" "%TG_EXE%" >> "%LOG_FILE%" 2>&1
if errorlevel 1 (
    echo [ERROR] Copy failed: %TG_EXE%
    echo [ERROR] Copy failed: %TG_EXE% >> "%LOG_FILE%"
    goto :tg_done
)

schtasks /query /tn "%TG_TASK%" >nul 2>&1
if not errorlevel 1 schtasks /delete /tn "%TG_TASK%" /f >> "%LOG_FILE%" 2>&1

schtasks /create /tn "%TG_TASK%" /tr "\"%TG_EXE%\"" /sc onlogon /rl highest /f >> "%LOG_FILE%" 2>&1
if not errorlevel 1 (
    echo [OK] Autostart task created.
    echo [OK] Autostart task created. >> "%LOG_FILE%"
) else (
    echo [WARN] Failed to create autostart task.
    echo [WARN] Failed to create autostart task. >> "%LOG_FILE%"
)

start "" /b "%TG_EXE%"
echo [OK] TgWsProxy launched.

:tg_done
echo.

echo ===================================================
echo   All done.
echo ===================================================
echo   Log file : %LOG_FILE%
echo ===================================================
echo.

set "FINAL_RC=0"
if %CNT_FAIL% gtr 0 set "FINAL_RC=1"

echo [BAT_DONE] rc=%FINAL_RC%
echo [BAT_DONE] rc=%FINAL_RC% >> "%LOG_FILE%"

if not defined REPO_FILE pause
exit /b %FINAL_RC%