#Requires -Version 5.1
# Per-user setup. Run as the normal user, after install.ps1 ran as administrator
# and Windows was restarted.
param(
    [string]$Distribution = 'Ubuntu',
    [switch]$SkipPreferences,
    [switch]$SkipWSL
)

$ErrorActionPreference = 'Stop'

function Write-Status {
    param(
        [string]$Message,
        [string]$Color = 'Cyan'
    )
    Write-Host ">>> $Message" -ForegroundColor $Color
}

function Write-WSLConfig {
    $totalMemoryGB = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
    $wslMemory = if ($totalMemoryGB -gt 32) {
        16  # Cap at 16GB for high-memory systems
    } elseif ($totalMemoryGB -gt 16) {
        8   # 8GB for systems with 16-32GB
    } else {
        [math]::Max(1, [math]::Floor($totalMemoryGB / 2))  # Half of the memory for low-memory systems
    }

    $totalCPUs = [Environment]::ProcessorCount
    $wslCpuCores = if ($totalCPUs -gt 16) {
        8   # Cap at 8 cores for high-CPU systems
    } else {
        [math]::Max(1, [math]::Floor($totalCPUs / 2))  # Half of the cores
    }

    Write-Status "Writing $env:USERPROFILE\.wslconfig..."
    @"
[wsl2]
# Limits WSL2's memory to n gigabytes
memory=${wslMemory}GB
# Enable UI applications
guiApplications = true

# Allocates n virtual CPU cores to WSL2
processors=${wslCpuCores}

# Enables localhost forwarding between Windows and Linux
# Disabled due to mirrored network mode
#localhostForwarding=true

# Uses mirrored networking mode to share the Windows network interface
networkingMode=mirrored
"@ | Tee-Object -FilePath "$env:USERPROFILE\.wslconfig"
}

function Install-UserWingetPackages {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Status "WinGet not found. Run install.ps1 as administrator first." -Color "Red"
        return
    }

    # MSIX packages, installed for the current user only
    $userPackages = @(
        'Microsoft.PowerShell'
    )

    $failed = @()
    foreach ($id in $userPackages) {
        Write-Status "Installing $id..."
        # Only the winget source, see install.ps1
        winget install --exact --id $id --source winget --scope user --silent `
            --accept-source-agreements --accept-package-agreements --disable-interactivity

        # 0x8A15002B: no newer version available, 0x8A150061: already installed
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 0x8A15002B -and $LASTEXITCODE -ne 0x8A150061) {
            $failed += '{0} (0x{1:X8})' -f $id, $LASTEXITCODE
        }
    }

    if ($failed.Count -gt 0) {
        Write-Status "Failed to install: $($failed -join ', ')" -Color "Red"
    } else {
        Write-Status "User packages installed successfully" -Color "Green"
    }
}

function Set-SSHConfig {
    $sshDir = Join-Path $env:USERPROFILE '.ssh'
    $sshConfig = Join-Path $sshDir 'config'

    New-Item -ItemType Directory -Force $sshDir | Out-Null

    if ((Test-Path $sshConfig) -and (Select-String -Path $sshConfig -Pattern '^\s*KexAlgorithms\s' -Quiet)) {
        Write-Status "$sshConfig already sets KexAlgorithms" -Color "Green"
        return
    }

    # Needs OpenSSH 9.9+ (winget's Microsoft.OpenSSH.Preview or Git's ssh).
    # The OpenSSH 9.5 shipped in System32 rejects this line; install.ps1 removes it.
    Write-Status "Adding post-quantum KexAlgorithms to $sshConfig..."
    Add-Content $sshConfig @"
Host *
    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256,curve25519-sha256@libssh.org
"@
}

function Set-RegistryValue {
    param(
        [string]$Path,
        [string]$Name,
        [object]$Value,
        [string]$Type = 'DWord'
    )
    try {
        if (-not (Test-Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    }
    catch {
        Write-Status "Could not set $Path\$Name`: $_" -Color "Yellow"
    }
}

function Set-WindowsPreferences {
    Write-Status "Applying Windows preferences..." -Color "Yellow"

    $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $search = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'

    # Dark mode, automatic accent color on Start, taskbar and title bars
    $personalize = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Set-RegistryValue $personalize 'AppsUseLightTheme' 0
    Set-RegistryValue $personalize 'SystemUsesLightTheme' 0
    Set-RegistryValue $personalize 'ColorPrevalence' 1
    Set-RegistryValue 'HKCU:\Software\Microsoft\Windows\DWM' 'ColorPrevalence' 1
    Set-RegistryValue 'HKCU:\Control Panel\Desktop' 'AutoColorization' 1

    # Taskbar: Start button on the left, no search box, task view, chat or Copilot button,
    # only on the main display, clock in the notification center
    Set-RegistryValue $advanced 'TaskbarAl' 0
    Set-RegistryValue $search 'SearchboxTaskbarMode' 0
    Set-RegistryValue $advanced 'ShowTaskViewButton' 0
    Set-RegistryValue $advanced 'TaskbarMn' 0
    Set-RegistryValue $advanced 'ShowCopilotButton' 0
    Set-RegistryValue $advanced 'MMTaskbarEnabled' 0
    Set-RegistryValue $advanced 'ShowClockInNotificationCenter' 1

    # Start menu: more pins, no most used or recently added apps, no recommendations
    Set-RegistryValue $advanced 'Start_Layout' 1
    Set-RegistryValue $advanced 'Start_TrackProgs' 0
    Set-RegistryValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start' 'ShowFrequentList' 0
    Set-RegistryValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Start' 'ShowRecentList' 0
    Set-RegistryValue $advanced 'Start_TrackDocs' 0
    Set-RegistryValue $advanced 'Start_IrisRecommendations' 0
    Set-RegistryValue $advanced 'Start_AccountNotifications' 0

    # Search: no web results, no cloud content (Microsoft and work account), no history.
    # The policy that turns off web results entirely needs admin rights: install.ps1.
    $searchSettings = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'
    Set-RegistryValue $search 'BingSearchEnabled' 0
    Set-RegistryValue $searchSettings 'IsMSACloudSearchEnabled' 0
    Set-RegistryValue $searchSettings 'IsAADCloudSearchEnabled' 0
    Set-RegistryValue $searchSettings 'IsDeviceSearchHistoryEnabled' 0

    # Lock screen without Windows Spotlight and widgets
    Set-RegistryValue $cdm 'RotatingLockScreenEnabled' 0
    Set-RegistryValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lock Screen' 'LockScreenWidgetsEnabled' 0

    # No silent reinstall of removed apps, no tips and suggestions, no advertising ID
    foreach ($name in @(
            'SilentInstalledAppsEnabled'
            'PreInstalledAppsEnabled'
            'OemPreInstalledAppsEnabled'
            'SystemPaneSuggestionsEnabled'
            'SoftLandingEnabled'
            'RotatingLockScreenOverlayEnabled'
            'SubscribedContent-310093Enabled'   # Welcome experience after updates
            'SubscribedContent-338387Enabled'   # Fun facts on the lock screen
            'SubscribedContent-338388Enabled'   # Suggestions in Start
            'SubscribedContent-338389Enabled'   # Tips
            'SubscribedContent-338393Enabled'   # Suggestions in Settings
            'SubscribedContent-353694Enabled'   # Suggestions in Settings
            'SubscribedContent-353696Enabled'   # Suggestions in Settings
        )) {
        Set-RegistryValue $cdm $name 0
    }
    Set-RegistryValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0

    # Explorer: file extensions and hidden files, open "This PC", no frequent folders,
    # recommendations or cloud files on Home, copy dialog with details
    $explorer = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
    Set-RegistryValue $advanced 'HideFileExt' 0
    Set-RegistryValue $advanced 'Hidden' 1
    Set-RegistryValue $advanced 'LaunchTo' 1
    Set-RegistryValue $explorer 'ShowFrequent' 0
    Set-RegistryValue $explorer 'ShowRecommendations' 0
    Set-RegistryValue $explorer 'ShowCloudFilesInQuickAccess' 0
    Set-RegistryValue "$explorer\OperationStatusManager" 'EnthusiastMode' 1

    # Clipboard history (Win+V), text suggestions for the hardware keyboard in all languages
    Set-RegistryValue 'HKCU:\Software\Microsoft\Clipboard' 'EnableClipboardHistory' 1
    Set-RegistryValue 'HKCU:\Software\Microsoft\Input\Settings' 'EnableHwkbTextPrediction' 1
    Set-RegistryValue 'HKCU:\Software\Microsoft\Input\Settings' 'MultilingualEnabled' 1

    # No game mode, the Xbox button does not open the Game Bar
    Set-RegistryValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 0
    Set-RegistryValue 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0

    # Windows Terminal as the default terminal (the IDs are those of Windows Terminal)
    Set-RegistryValue 'HKCU:\Console\%%Startup' 'DelegationConsole' '{2EACA947-7F5F-4CFA-BA87-8F7FBEEFBE69}' 'String'
    Set-RegistryValue 'HKCU:\Console\%%Startup' 'DelegationTerminal' '{E12CFF52-A866-4C77-9A90-F570A7AA2C6B}' 'String'

    # Classic context menu without "Show more options"
    Set-RegistryValue 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' '(default)' '' 'String'

    # Ask before moving files to the Recycle Bin: bit 0x04 of byte 4 in ShellState
    # is fNoConfirmRecycle
    $shellState = (Get-ItemProperty -Path $explorer -Name 'ShellState' -ErrorAction SilentlyContinue).ShellState
    if ($shellState -and $shellState.Length -gt 4) {
        $shellState[4] = $shellState[4] -band 0xFB
        Set-RegistryValue $explorer 'ShellState' $shellState 'Binary'
    } else {
        Write-Status "ShellState not found, delete confirmation not changed" -Color "Yellow"
    }

    # Desktop: only the Recycle Bin of the system icons
    $desktopIcons = "$explorer\HideDesktopIcons\NewStartPanel"
    Set-RegistryValue $desktopIcons '{645FF040-5081-101B-9F08-00AA002F954E}' 0   # Recycle Bin
    Set-RegistryValue $desktopIcons '{20D04FE0-3AEA-1069-A2D8-08002B30309D}' 1   # This PC
    Set-RegistryValue $desktopIcons '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' 1   # User folder
    Set-RegistryValue $desktopIcons '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' 1   # Network
    Set-RegistryValue $desktopIcons '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}' 1   # Control Panel
    Set-RegistryValue $desktopIcons '{2cc5ca98-6485-489a-920e-b3e88a6ccce3}' 1   # Learn about this picture

    # Only on the first run, so pins and shortcuts made later survive:
    # unpin everything from the taskbar, delete the shortcuts on the desktop
    $marker = 'HKCU:\Software\MarcJose\shell'
    if (-not (Get-ItemProperty -Path $marker -Name 'FirstRunCleanupDone' -ErrorAction SilentlyContinue)) {
        Write-Status "Unpinning all apps from the taskbar..."
        Remove-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband' -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\*" -Force -ErrorAction SilentlyContinue

        Write-Status "Deleting the shortcuts on the desktop..."
        Get-ChildItem -Path ([Environment]::GetFolderPath('Desktop')) -Filter '*.lnk' -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue

        Set-RegistryValue $marker 'FirstRunCleanupDone' 1
    }

    # Killed rather than closed, so Explorer cannot write its old state back.
    # Windows starts it again by itself.
    Write-Status "Restarting Explorer..."
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Write-Status "Windows preferences applied" -Color "Green"
}

function Install-WSLDistribution {
    if (-not (Get-Command wsl -ErrorAction SilentlyContinue)) {
        throw "wsl.exe not found. Run install.ps1 as administrator and restart Windows first."
    }

    # wsl.exe writes UTF-16 unless told otherwise
    $env:WSL_UTF8 = '1'
    $installed = @(wsl --list --quiet 2>$null) | ForEach-Object { $_.Trim() }

    if ($installed -contains $Distribution) {
        Write-Status "$Distribution is already installed" -Color "Green"
    } else {
        Write-Status "Installing $Distribution. Create your Linux user, then type 'exit' to continue here." -Color "Yellow"
        wsl --install --distribution $Distribution
        if ($LASTEXITCODE -ne 0) {
            throw "wsl --install --distribution $Distribution failed with exit code $LASTEXITCODE"
        }

        # Let the virtual disk give unused space back to Windows. Only right after the
        # installation: the disk must not be in use, and after "wsl --terminate" WSL still
        # holds it (ERROR_SHARING_VIOLATION), so this needs "wsl --shutdown", which would
        # stop every running distribution on a later run.
        Write-Status "Enabling sparse virtual disk for $Distribution..."
        wsl --shutdown
        wsl --manage $Distribution --set-sparse true
        if ($LASTEXITCODE -ne 0) {
            Write-Status "Could not enable the sparse virtual disk (exit code $LASTEXITCODE). Later: wsl --shutdown; wsl --manage $Distribution --set-sparse true" -Color "Yellow"
        }
    }

    # Docker Desktop registers docker-desktop when it first starts, often before the
    # distribution is installed, and the first one registered becomes the default
    Write-Status "Making $Distribution the default distribution..."
    wsl --set-default $Distribution
    if ($LASTEXITCODE -ne 0) {
        Write-Status "Could not make $Distribution the default (exit code $LASTEXITCODE)" -Color "Yellow"
    }
}

function Start-UserSetup {
    Write-Status "Starting user setup..." -Color "Yellow"

    try {
        Install-UserWingetPackages
        Set-SSHConfig

        if (-not $SkipPreferences) {
            Set-WindowsPreferences
        }

        if (-not $SkipWSL) {
            Write-WSLConfig
            Install-WSLDistribution
        }

        Write-Status "User setup completed successfully!" -Color "Green"
    }
    catch {
        Write-Status "User setup failed: $_" -Color "Red"
    }
}

Start-UserSetup
