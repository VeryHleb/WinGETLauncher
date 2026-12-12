@echo off
chcp 65001 >nul
setlocal

:: Проверка прав администратора
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Запустите скрипт от имени администратора.
    pause
    exit /b 1
)

echo [INFO] Завершение активных процессов winget и AppInstaller...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "Get-Process -Name 'winget','AppInstaller' -ErrorAction SilentlyContinue | Stop-Process -Force"

echo [INFO] Удаление пакета Microsoft.DesktopAppInstaller для текущего пользователя...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "Get-AppxPackage -Name 'Microsoft.DesktopAppInstaller' | Remove-AppxPackage -ErrorAction SilentlyContinue"

echo [INFO] Удаление предустановленного пакета Microsoft.DesktopAppInstaller...
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq 'Microsoft.DesktopAppInstaller' } | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue"

where winget >nul 2>&1
if %errorlevel% equ 0 (
    echo [WARN] winget всё ещё доступен в системе. Возможно, требуется перезагрузка.
) else (
    echo [OK] winget успешно удалён.
)

pause
exit /b 0