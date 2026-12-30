#Requires -Version 5.1
<#
.SYNOPSIS
    Per-user part of the Windows 11 setup. Run after setup.ps1 and a restart.

.DESCRIPTION
    Run as the normal user in a PowerShell that is not elevated. Every step
    can run again.

    Steps (skip any with -Skip):
      packages     PowerShell 7 and command line tools, such as fd and zoxide (winget, for this user)
      modules      PowerShell modules: PSWindowsUpdate, PSFzf
      vscode       VS Code extensions
      sshconfig    ~/.ssh/config, or only post-quantum KexAlgorithms if it is there already
      preferences  Windows settings: dark mode, taskbar, Start, Explorer, ...
      profile      windows\install.ps1 -Release (profile loader, Git include)
      wsl          %UserProfile%\.wslconfig, and Ubuntu 26.04 or Arch Linux as default

.PARAMETER Skip
    Steps to leave out, e.g. -Skip preferences,wsl
.PARAMETER Distribution
    WSL distribution to install, such as Ubuntu-26.04 or archlinux. Without it, the
    script asks, unless one of these two is already installed.
#>
param(
    [ValidateSet('packages', 'modules', 'vscode', 'sshconfig', 'preferences', 'wsl', 'profile')]
    [string[]]$Skip = @(),
    [string]$Distribution = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'wsl.ps1')

if (Test-Admin) { throw 'Run user.ps1 from a normal PowerShell, not as administrator.' }

# The profile runs local scripts; RemoteSigned for the current user is enough
# (files from a git clone carry no Mark of the Web).
$policy = Get-ExecutionPolicy -Scope CurrentUser
if ($policy -notin 'RemoteSigned', 'Unrestricted', 'Bypass') {
    # Saves the setting, but still throws when a narrower scope overrides it, e.g.
    # "-Scope Process Bypass" from the README. So check the result instead.
    try { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force } catch { Write-Verbose "$_" }
    if ((Get-ExecutionPolicy -Scope CurrentUser) -eq 'RemoteSigned') {
        Write-Status 'Execution policy (CurrentUser): RemoteSigned'
    } else {
        Write-Warning 'Could not set the execution policy to RemoteSigned; the profile may not load.'
    }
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
        Write-Warning "Could not set $Path\${Name}: $_"
    }
}

#==============================================================================
Invoke-Step packages {
    # Packages for this user only. PowerShell is MSIX, provisioning it for all users
    # is often blocked by policy (access denied); winget refuses portable
    # packages, which are the others here, in an elevated session (0x8A15007D). Everything
    # else: configuration.winget.
    # 0x8A15002B: no newer version available, 0x8A150061: already installed
    $failed = @()
    $packages = @(
        'Microsoft.PowerShell'
        'sharkdp.fd'
        'dandavison.delta'
        'ajeetdsouza.zoxide'
        'BurntSushi.ripgrep.MSVC'
        'sharkdp.bat'
        'AGWA.git-crypt'
        'albertony.npiperelay'                  # forwards the Windows ssh-agent into WSL
    )
    foreach ($id in $packages) {
        try {
            Invoke-Native winget @('install', '--exact', '--id', $id, '--source', 'winget',
                '--scope', 'user', '--silent', '--accept-source-agreements', '--accept-package-agreements',
                '--disable-interactivity') -AllowedExitCodes @(0, 0x8A15002B, 0x8A150061)
        } catch { $failed += $id }
    }
    Update-SessionPath
    if ($failed.Count -gt 0) { throw "not installed: $($failed -join ', ')" }
}

#==============================================================================
Invoke-Step modules {
    # PSResourceGet comes with PowerShell 7.4+. PowerShell 7 and Windows
    # PowerShell 5.1 use different user module folders, so the modules are
    # installed for 7 and saved into the 5.1 folder as well.
    # MSIX: pwsh.exe is an alias in %LOCALAPPDATA%\Microsoft\WindowsApps.
    Update-SessionPath
    if (-not (Test-Command pwsh)) { throw 'PowerShell 7 not found (step packages).' }
    $ps5Modules = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Modules'
    New-Item -ItemType Directory -Path $ps5Modules -Force | Out-Null
    # Only PSGallery: PowerShell 7.7 also asks the Microsoft registry (mcr.microsoft.com)
    # and gives up when the module is not there.
    # Single quotes only: Windows PowerShell 5.1 drops double quotes in arguments
    # of native programs.
    $command = @(
        "`$ErrorActionPreference = 'Stop'"
        "`$names = 'PSWindowsUpdate', 'PSFzf'"
        "Install-PSResource -Name `$names -Repository PSGallery -Scope CurrentUser -TrustRepository"
        "Save-PSResource -Name `$names -Repository PSGallery -TrustRepository -Path '$($ps5Modules -replace "'", "''")'"
    ) -join '; '
    Invoke-Native pwsh @('-NoProfile', '-NonInteractive', '-Command', $command)
}

#==============================================================================
Invoke-Step vscode {
    Update-SessionPath
    if (-not (Test-Command code)) { Write-Warning 'VS Code not found; extensions skipped.'; return }
    $extensions = @(
        'EditorConfig.EditorConfig'
        'GitHub.vscode-github-actions'
        'GitHub.vscode-pull-request-github'
        'GitHub.remotehub'
        'ms-dotnettools.vscode-dotnet-runtime'
        'ms-vscode-remote.remote-ssh'
        'ms-vscode-remote.remote-ssh-edit'
        'ms-vscode-remote.remote-wsl'
        'ms-vscode.remote-explorer'
        'ms-vscode.remote-repositories'
    )
    $present = @(code --list-extensions)
    foreach ($extension in $extensions) {
        if ($present -contains $extension) { continue }
        code --install-extension $extension --force | Out-Null
        if ($LASTEXITCODE -ne 0) { Write-Warning "Extension $extension failed (exit $LASTEXITCODE)" }
        else { Write-Host "  installed $extension" }
    }
}

#==============================================================================
Invoke-Step sshconfig {
    $sshDir = Join-Path $env:USERPROFILE '.ssh'
    $sshConfig = Join-Path $sshDir 'config'
    New-Item -ItemType Directory -Force $sshDir | Out-Null
    # Both need OpenSSH 9.9+ (Microsoft.OpenSSH.Preview or Git's ssh). The 9.5 client shipped with
    # Windows rejects the algorithms; setup.ps1 removes it.
    if (-not (Test-Path $sshConfig)) {
        Copy-Item (Join-Path $PSScriptRoot 'ssh_config') $sshConfig
        Write-Host "  $sshConfig created"
        return
    }
    if (Select-String -Path $sshConfig -Pattern '^\s*KexAlgorithms\s' -Quiet) {
        Write-Host "  $sshConfig already sets KexAlgorithms"
        return
    }
    # Leading empty line: an existing file may not end with a newline.
    Add-Content -Path $sshConfig -Value @(
        ''
        'Host *'
        '    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256,curve25519-sha256@libssh.org'
    )
    Write-Host "  KexAlgorithms added to $sshConfig"
}

#==============================================================================
Invoke-Step preferences {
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
    # The policy that turns off web results entirely needs admin rights: setup.ps1.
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
    $shellState = Get-ItemProperty -Path $explorer -Name 'ShellState' -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty ShellState
    if ($shellState -and $shellState.Length -gt 4) {
        $shellState[4] = $shellState[4] -band 0xFB
        Set-RegistryValue $explorer 'ShellState' $shellState 'Binary'
    } else {
        Write-Warning 'ShellState not found, delete confirmation not changed'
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
}

#==============================================================================
Invoke-Step profile {
    # -Release: switch the clone to the newest signed release; without it the
    # clone stays on its branch and never updates itself.
    & (Join-Path $PSScriptRoot 'install.ps1') -Release
}

#==============================================================================
# Last: the first start of the distribution opens an interactive Linux shell.
Invoke-Step wsl {
    # Native wsl.exe writes to stderr; exit codes decide (see Invoke-Native).
    $ErrorActionPreference = 'Continue'
    # wsl.exe writes UTF-16 unless told otherwise
    $env:WSL_UTF8 = '1'

    $wslConfig = Join-Path $env:USERPROFILE '.wslconfig'
    if (Test-Path -LiteralPath $wslConfig) {
        Write-Host "  $wslConfig exists, left unchanged (recommended keys: see docs/usage.md)"
    } else {
        $memoryGB = [math]::Floor((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
        $wslMemory = [math]::Max(2, [math]::Min(16, [math]::Floor($memoryGB / 2)))
        $wslCpus = [math]::Max(1, [math]::Min(8, [math]::Floor([Environment]::ProcessorCount / 2)))
        Write-Utf8File -Path $wslConfig -Content (@(
            '[wsl2]',
            '# Half of RAM and CPU threads, at most 16 GB and 8 threads',
            "memory=${wslMemory}GB",
            "processors=$wslCpus",
            '# Share the Windows network interfaces; localhost works both ways',
            'networkingMode=mirrored',
            '# DNS through Windows (VPN-friendly); WSL writes resolv.conf',
            'dnsTunneling=true',
            'autoProxy=true',
            'guiApplications=true',
            '',
            '[experimental]',
            '# Give unused memory back to Windows, shrink the virtual disk',
            'autoMemoryReclaim=gradual',
            'sparseVhd=true',
            ''
        ) -join "`r`n")
        Write-Host "  written $wslConfig"
    }

    $installed = @(wsl.exe --list --quiet 2>$null | ForEach-Object { $_.Trim() })
    $Distribution = Select-WslDistribution -Wanted $Distribution -Installed $installed
    if (-not $Distribution) {
        Write-Host '  Ubuntu and Arch Linux are already installed, nothing to do'
        return
    }
    if ($installed -contains $Distribution) {
        Write-Host "  $Distribution already installed"
    } else {
        $hint = if ($Distribution -eq $WslArch) { 'It starts as root.' } else { 'Create your Linux user.' }
        Write-Status "Installing $Distribution. $hint Then type 'exit' to continue here." -Color Yellow
        Invoke-Native wsl.exe @('--install', '--distribution', $Distribution)

        # Let the virtual disk give unused space back to Windows. Only right after the
        # installation: the disk must not be in use, and after "wsl --terminate" WSL still
        # holds it (ERROR_SHARING_VIOLATION), so this needs "wsl --shutdown", which would
        # stop every running distribution on a later run.
        wsl.exe --shutdown
        wsl.exe --manage $Distribution --set-sparse true
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Could not enable the sparse virtual disk (exit code $LASTEXITCODE). Later: wsl --shutdown; wsl --manage $Distribution --set-sparse true"
        }
    }

    # Docker Desktop, if installed, may have registered docker-desktop first, and the
    # first distribution becomes the default.
    Invoke-Native wsl.exe @('--set-default', $Distribution)
    Write-Host "  Next, inside ${Distribution}:"
    Get-WslNextStep $Distribution | ForEach-Object { Write-Host "    $_" }
}

if ($FailedSteps.Count -gt 0) { Write-Warning "Failed steps: $($FailedSteps -join ', ')" }
Write-Status 'User setup finished.' -Color Green
