$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$zipPath   = Join-Path $scriptDir 'winget.zip'
$logPath   = Join-Path $scriptDir 'install_winget.log'

function Write-Log {
    param(
        [string]$Message,
        [string]$Color = ''
    )
    $ts   = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "[$ts] $Message"
    if ($Color) {
        Write-Host $line -ForegroundColor $Color
    } else {
        Write-Host $line
    }
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

function Test-WingetWorking {
    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $cmd) { return $false }
    try {
        & winget --version 1>$null 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Ensure-AppxServices {
    $services = @('AppXSvc', 'StateRepository', 'clipsvc', 'msiserver')
    Write-Log "Checking AppX and related services..."

    foreach ($name in $services) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if (-not $svc) {
            Write-Log "Service not found (skipped): $name" "DarkGray"
            continue
        }

        try {
            if ($svc.StartType -ne [System.ServiceProcess.ServiceStartMode]::Automatic) {
                Set-Service -Name $name -StartupType Automatic -ErrorAction Stop
                Write-Log "Set startup type to Automatic: $name" "Cyan"
            }
        } catch {
            Write-Log "Could not change startup type for $name ($($svc.StartType)): $($_.Exception.Message)" "Yellow"
        }

        try {
            $svc.Refresh()
            if ($svc.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
                Start-Service -Name $name -ErrorAction Stop
                Write-Log "Started service: $name" "Green"
            } else {
                Write-Log "Service already running: $name"
            }
        } catch {
            Write-Log "Could not start service $name ($($svc.Status)): $($_.Exception.Message)" "Yellow"
        }
    }
}

try {
    Write-Log "=========================================="
    Write-Log "Start install_winget.ps1"
    Write-Log "Script dir: $scriptDir"
    Write-Log "Zip path:   $zipPath"

    if (Test-WingetWorking) {
        Write-Log "winget is already installed and working." "Green"
        if (Test-Path -LiteralPath $zipPath) {
            Remove-Item -LiteralPath $zipPath -Force
            Write-Log "Removed winget.zip." "Green"
        }
        exit 0
    }

    if (-not (Test-Path -LiteralPath $zipPath)) {
        throw "Archive not found: $zipPath"
    }

    Ensure-AppxServices

    $extractDir = Join-Path $env:TEMP ('winget_extract_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $extractDir -Force | Out-Null

    $packages = @(
        @{ File = '1.Appx';       Name = 'Microsoft.UI.Xaml.2.8';          PassToBundleDeps = $false }
        @{ File = '2.Appx';       Name = 'Microsoft.VCLibs.140.00';        PassToBundleDeps = $true  }
        @{ File = '3.Appx';       Name = 'Microsoft.VCLibs.140.00.UWPDesktop'; PassToBundleDeps = $true }
        @{ File = '4.Msix';       Name = 'Microsoft.WindowsAppRuntime.1.8'; PassToBundleDeps = $true }
        @{ File = '5.Msixbundle'; Name = 'Microsoft.DesktopAppInstaller';    PassToBundleDeps = $false }
    )

    try {
        Write-Log "Extracting $zipPath to $extractDir..."
        Expand-Archive -LiteralPath $zipPath -DestinationPath $extractDir -Force

        $bundleDepPaths = @()
        foreach ($item in $packages) {
            $pkgPath = Join-Path $extractDir $item.File
            if (-not (Test-Path -LiteralPath $pkgPath)) {
                throw "Missing file in archive: $($item.File)"
            }

            Write-Log "Installing $($item.File) ($($item.Name))..."
            if ($item.File -eq '5.Msixbundle') {
                if ($bundleDepPaths.Count -gt 0) {
                    Add-AppxPackage -Path $pkgPath -DependencyPath $bundleDepPaths
                } else {
                    Add-AppxPackage -Path $pkgPath
                }
            } else {
                Add-AppxPackage -Path $pkgPath
                if ($item.PassToBundleDeps) {
                    $bundleDepPaths += $pkgPath
                }
            }

            $installed = Get-AppxPackage -Name $item.Name -ErrorAction SilentlyContinue
            if (-not $installed) {
                throw "Package verification failed after installing $($item.File) ($($item.Name))."
            }
            Write-Log "Verified: $($item.Name) v$($installed.Version)" "Green"
        }

        if (-not (Test-WingetWorking)) {
            throw "winget command still does not run after installing 5.Msixbundle."
        }

        Write-Log "winget installed and verified successfully." "Green"
        Remove-Item -LiteralPath $zipPath -Force
        Write-Log "Removed winget.zip." "Green"
        exit 0
    } finally {
        if ($extractDir -and (Test-Path -LiteralPath $extractDir)) {
            Remove-Item -LiteralPath $extractDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Log "Cleaned temp directory: $extractDir"
        }
    }
} catch {
    $hr = $_.Exception.HResult
    $hrHex = if ($hr) { ('0x{0:X8}' -f ($hr -band 0xFFFFFFFF)) } else { 'N/A' }
    Write-Log ("ERROR ($hrHex): " + $_.Exception.Message) "Red"
    if ($_.InvocationInfo -and $_.InvocationInfo.PositionMessage) {
        Write-Log ($_.InvocationInfo.PositionMessage.Trim()) "Yellow"
    }
    Write-Host ""
    Write-Host "Installation failed ($hrHex). Log saved to: $logPath" -ForegroundColor Yellow
    [void](Read-Host "Press Enter to close")
    exit 1
}