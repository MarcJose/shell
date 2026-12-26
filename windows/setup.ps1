#Requires -Version 5.1
<#
.SYNOPSIS
    Machine-wide part of the Windows 11 setup. user.ps1 does the rest.

.DESCRIPTION
    Run once from an elevated PowerShell (5.1 is fine on a fresh machine)
    inside the clone, restart Windows, then run user.ps1 as the normal user.
    Every step can run again without changing anything.

    Steps (skip any with -Skip):
      debloat   remove preinstalled apps that are rarely wanted
      openssh   remove the old OpenSSH client that ships with Windows
      packages  winget configure --file windows\configuration.winget
      sudo      enable the built-in sudo (Windows 11 24H2+), inline mode
      sshagent  start the OpenSSH agent automatically (used by WSL), no SSH server
      system    post-quantum TLS, long paths, no web results in Start,
                no shortcuts on the public desktop
      wsl       enable WSL (the distribution comes with user.ps1)

.PARAMETER Skip
    Steps to leave out, e.g. -Skip debloat,wsl
.PARAMETER NoRestart
    Do not offer a restart at the end.
#>
param(
    [ValidateSet('debloat', 'openssh', 'packages', 'sudo', 'sshagent', 'system', 'wsl')]
    [string[]]$Skip = @(),
    [switch]$NoRestart
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

if (-not (Test-Admin)) { throw 'Run setup.ps1 from an elevated PowerShell (Run as administrator).' }
$build = [Environment]::OSVersion.Version.Build
if ($build -lt 22621) { throw "Windows 11 22H2 or newer required (build $build found)." }
if (-not (Test-Command winget)) {
    throw 'winget missing. Install or repair "App Installer" from the Microsoft Store, then run again.'
}

$restartNeeded = $false

# No SSH server in use now: step sshagent disables the one from the OpenSSH package.
# As a file, so that the next run still does it if this one is interrupted.
$sshServerMarker = Join-Path $StateDir 'disable-sshd'
$sshServer = Get-Service -Name sshd -ErrorAction SilentlyContinue
if (-not $sshServer -or ($sshServer.Status -ne 'Running' -and $sshServer.StartType -ne 'Automatic')) {
    New-Item -ItemType Directory -Path $StateDir -Force | Out-Null
    New-Item -ItemType File -Path $sshServerMarker -Force | Out-Null
}

#==============================================================================
Invoke-Step debloat {
    # Windows 11 apps. Some only exist in older 11 builds (Cortana, Mail, Maps, People,
    # Movies & TV) or arrive later through the Store (Copilot, Office Hub, Family).
    # Kept on purpose: Store, App Installer (winget), Terminal, Notepad, Paint, Photos,
    # Calculator, Camera, codecs, Edge, Teams, OneDrive and Microsoft.ScreenSketch
    # (the Snipping Tool behind Win+Shift+S).
    $apps = @(
        'Clipchamp.Clipchamp'
        'Microsoft.549981C3F5F10'               # Cortana
        'Microsoft.BingNews'
        'Microsoft.BingSearch'
        'Microsoft.BingWeather'
        'Microsoft.Copilot'
        'Microsoft.Edge.GameAssist'
        'Microsoft.GamingApp'                   # Xbox
        'Microsoft.GetHelp'
        'Microsoft.Getstarted'                  # Tips
        'Microsoft.MicrosoftOfficeHub'
        'Microsoft.MicrosoftSolitaireCollection'
        'Microsoft.MicrosoftStickyNotes'
        'Microsoft.OutlookForWindows'
        'Microsoft.People'
        'Microsoft.PowerAutomateDesktop'
        'Microsoft.Todos'
        'Microsoft.Windows.DevHome'
        'Microsoft.WindowsAlarms'
        'microsoft.windowscommunicationsapps'   # Mail and Calendar
        'Microsoft.WindowsFeedbackHub'
        'Microsoft.WindowsMaps'
        'Microsoft.WindowsSoundRecorder'
        'Microsoft.Xbox.TCUI'
        'Microsoft.XboxGamingOverlay'
        'Microsoft.XboxIdentityProvider'
        'Microsoft.XboxSpeechToTextOverlay'
        'Microsoft.YourPhone'                   # Phone Link
        'Microsoft.ZuneMusic'                   # Media Player
        'Microsoft.ZuneVideo'                   # Movies & TV
        'MicrosoftCorporationII.MicrosoftFamily'
        'MicrosoftCorporationII.QuickAssist'
        'MicrosoftWindows.Client.WebExperience' # Widgets
        'MicrosoftWindows.CrossDevice'          # Phone Link companion
    )
    # Provisioned packages first (they would come back for new users), then the
    # installed ones. Every app on its own: some cannot be removed on some builds.
    $provisioned = @(Get-AppxProvisionedPackage -Online)
    $installed = @(Get-AppxPackage -AllUsers)
    foreach ($app in $apps) {
        try {
            foreach ($package in ($provisioned | Where-Object DisplayName -eq $app)) {
                Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName | Out-Null
            }
            foreach ($package in ($installed | Where-Object Name -eq $app)) {
                Remove-AppxPackage -Package $package.PackageFullName -AllUsers
                Write-Host "  removed $app"
            }
        } catch {
            Write-Warning "Could not remove ${app}: $($_.Exception.Message)"
        }
    }
}

#==============================================================================
Invoke-Step openssh {
    # The OpenSSH 9.5 client shipped with Windows rejects the mlkem768x25519-sha256
    # KexAlgorithms that user.ps1 writes to ~/.ssh/config. Microsoft.OpenSSH.Preview
    # from configuration.winget replaces it. Before the packages step, because both
    # register the same ssh-agent service. Not without that step: no ssh would be left.
    $newSsh = Join-Path $env:ProgramFiles 'OpenSSH\ssh.exe'
    if ($Skip -contains 'packages' -and -not (Test-Path $newSsh)) {
        Write-Warning 'Step packages is skipped and the new OpenSSH is missing; old client kept.'
        return
    }
    $clients = @(Get-WindowsCapability -Online -Name 'OpenSSH.Client*' | Where-Object State -eq 'Installed')
    if ($clients.Count -eq 0) { Write-Host '  old OpenSSH client is not installed'; return }
    foreach ($client in $clients) {
        Remove-WindowsCapability -Online -Name $client.Name | Out-Null
        Write-Host "  removed $($client.Name)"
    }
    # Already installed: reinstall it, so its ssh-agent service is registered again.
    if (Test-Path $newSsh) {
        Invoke-Native winget @('install', '--exact', '--id', 'Microsoft.OpenSSH.Preview', '--source', 'winget',
            '--scope', 'machine', '--force', '--silent', '--accept-source-agreements',
            '--accept-package-agreements', '--disable-interactivity')
    }
}

#==============================================================================
Invoke-Step packages {
    # A fresh Windows 11 ships winget 1.6, where "configure" is still switched off
    # and enabling it needs the Store. Newer versions work out of the box.
    # 0x8A15002B: no newer version available
    if ([version]((winget --version) -replace '^v|-.*$') -lt [version]'1.10') {
        Write-Host '  updating winget itself (App Installer)...'
        Invoke-Native winget @('upgrade', '--exact', '--id', 'Microsoft.AppInstaller', '--source', 'winget',
            '--silent', '--accept-source-agreements', '--accept-package-agreements',
            '--disable-interactivity') -AllowedExitCodes @(0, 0x8A15002B)
    }

    # A failing package (removed from winget, hash mismatch) does not stop the
    # others; winget lists the failed units itself and returns an error.
    # Second attempt: on a fresh Windows the Store updates the App Installer in the
    # background and kills a running winget. What is already installed is skipped.
    $configure = @('configure', '--file', (Join-Path $PSScriptRoot 'configuration.winget'),
        '--accept-configuration-agreements', '--disable-interactivity')
    try {
        try {
            Invoke-Native winget $configure
        } catch {
            Write-Warning "$($_.Exception.Message); trying once more in 30 seconds"
            Start-Sleep -Seconds 30
            Invoke-Native winget $configure
        }
    } finally {
        Update-SessionPath
    }
}

#==============================================================================
Invoke-Step sudo {
    if (Test-Command sudo.exe) {
        # "normal" = inline: output in the same window, like sudo on Linux.
        Invoke-Native sudo.exe @('config', '--enable', 'normal')
    } else {
        Write-Warning 'sudo.exe not found (needs Windows 11 24H2 or newer).'
    }
}

#==============================================================================
Invoke-Step sshagent {
    # Microsoft.OpenSSH.Preview always brings the SSH server along and starts it.
    # Only the client and the agent are wanted here, and with mirrored networking the
    # server takes port 22 away from WSL: installing openssh-server there then fails.
    $server = Get-Service -Name sshd -ErrorAction SilentlyContinue
    if ($server -and (Test-Path -LiteralPath $sshServerMarker)) {
        Set-Service -Name sshd -StartupType Disabled
        Stop-Service -Name sshd -Force
        Remove-Item -LiteralPath $sshServerMarker
        Write-Host '  sshd: disabled (came with the OpenSSH package)'
    } elseif ($server -and $server.Status -eq 'Running') {
        Write-Warning 'The Windows SSH server (sshd) is running. On port 22 it blocks openssh-server in WSL and linux/setup/ubuntu.sh fails; if you do not need it: Set-Service sshd -StartupType Disabled; Stop-Service sshd'
    }

    $service = Get-Service -Name ssh-agent -ErrorAction SilentlyContinue
    if (-not $service) {
        Write-Warning 'Service ssh-agent not found (OpenSSH missing?).'
    } else {
        if ($service.StartType -ne 'Automatic') { Set-Service -Name ssh-agent -StartupType Automatic }
        if ($service.Status -ne 'Running') { Start-Service -Name ssh-agent }
        Write-Host '  ssh-agent: automatic, running (keys: ssh-add, or KeePassXC SSH agent integration)'
    }
}

#==============================================================================
Invoke-Step system {
    # Schannel (system TLS), not SSH: prefer the hybrid post-quantum key exchange.
    # Older Windows builds do not know the curve; the other settings still apply.
    $curve = 'X25519_MLKEM768'
    try {
        # Get-TlsEccCurve returns the whole list as one object; ForEach-Object unrolls it
        $curves = @(Get-TlsEccCurve | ForEach-Object { $_ })
        if ($curves.Count -eq 0 -or $curves[0] -ne $curve) {
            Enable-TlsEccCurve -Name $curve -Position 0
            $script:restartNeeded = $true
            Write-Host "  $curve is now the preferred TLS curve (after a restart)"
        }
    } catch {
        Write-Warning "Could not enable ${curve}: $($_.Exception.Message)"
    }

    # Paths over 260 characters, for Git checkouts and node_modules
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name 'LongPathsEnabled' -Value 1 -Type DWord

    # No web results in the Start menu search. Here and not in user.ps1: normal users
    # cannot write to Software\Policies, not even in HKCU.
    # Not here: the widgets policy (Dsh\AllowNewsAndInterests). Windows blocks scripts
    # from writing it (UCPD), and removing MicrosoftWindows.Client.WebExperience in
    # the debloat step is enough; the weather on the taskbar is gone after a restart.
    $policyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
    if (-not (Test-Path $policyPath)) { New-Item -Path $policyPath -Force | Out-Null }
    New-ItemProperty -Path $policyPath -Name 'DisableSearchBoxSuggestions' -Value 1 -PropertyType DWord -Force | Out-Null

    # Installers put their shortcuts on the desktop of all users, updates often again
    Get-ChildItem -Path "$env:PUBLIC\Desktop" -Filter '*.lnk' -ErrorAction SilentlyContinue |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

#==============================================================================
Invoke-Step wsl {
    # Native wsl.exe writes to stderr; exit codes decide (see Invoke-Native).
    $ErrorActionPreference = 'Continue'
    # wsl --install enables the Windows features itself (no dism needed).
    # "wsl --version" only works with the current (Store) WSL; the old inbox
    # stub prints help and fails. Independent of installed distributions.
    wsl.exe --version 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Invoke-Native wsl.exe @('--install', '--no-distribution')
        $script:restartNeeded = $true
    } else {
        wsl.exe --update | Out-Null
    }
}

if ($FailedSteps.Count -gt 0) { Write-Warning "Failed steps: $($FailedSteps -join ', ')" }
Write-Status 'Machine setup finished.' -Color Green
Write-Status "Next: restart Windows, then in a normal (not elevated) PowerShell: & '$(Join-Path $PSScriptRoot 'user.ps1')'"
if ($restartNeeded -and -not $NoRestart) {
    $answer = Read-Host 'A restart is needed. Restart now? (y/n)'
    if ($answer -eq 'y') { Restart-Computer }
}
