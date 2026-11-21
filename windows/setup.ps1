#Requires -Version 5.1
<#
.SYNOPSIS
    Sets up Windows 11: apps (winget), PowerShell modules, ssh-agent, WSL, profile.

.DESCRIPTION
    Run once from an elevated PowerShell (5.1 is fine on a fresh machine)
    inside the clone. Every step can run again without changing anything.

    Steps (skip any with -Skip):
      debloat   remove preinstalled apps that are rarely wanted
      packages  winget configure --file windows\configuration.winget
      sudo      enable the built-in sudo (Windows 11 24H2+), inline mode
      sshagent  start the OpenSSH agent automatically (used by WSL)
      modules   PowerShell modules: PSWindowsUpdate, PSFzf
      vscode    VS Code extensions
      wsl       WSL with Ubuntu 26.04 and %UserProfile%\.wslconfig
      profile   windows\install.ps1 (profile loader, Git include)

.PARAMETER Skip
    Steps to leave out, e.g. -Skip debloat,wsl
.PARAMETER NoRestart
    Do not offer a restart at the end.
#>
param(
    [ValidateSet('debloat', 'packages', 'sudo', 'sshagent', 'modules', 'vscode', 'wsl', 'profile')]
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

# The profile runs local scripts; RemoteSigned for the current user is enough
# (files from a git clone carry no Mark of the Web).
$policy = Get-ExecutionPolicy -Scope CurrentUser
if ($policy -notin 'RemoteSigned', 'Unrestricted', 'Bypass') {
    Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
    Write-Status 'Execution policy (CurrentUser): RemoteSigned'
}

$restartNeeded = $false
function Invoke-Step([string]$Name, [scriptblock]$Body) {
    if ($Skip -contains $Name) { Write-Status "Skipping $Name" -Color DarkGray; return }
    Write-Status "Step: $Name" -Color Yellow
    & $Body
}

#==============================================================================
Invoke-Step debloat {
    # Still shipped with current Windows 11 builds and rarely wanted. Kept on
    # purpose: Snipping Tool (ScreenSketch), Media Player (ZuneMusic), Teams,
    # Outlook, Xbox apps needed by Game Pass, and frameworks.
    $apps = @(
        'Clipchamp.Clipchamp'
        'Microsoft.BingNews'
        'Microsoft.BingSearch'
        'Microsoft.BingWeather'
        'Microsoft.GetHelp'
        'Microsoft.Getstarted'
        'Microsoft.MicrosoftOfficeHub'
        'Microsoft.MicrosoftSolitaireCollection'
        'Microsoft.MicrosoftStickyNotes'
        'Microsoft.PowerAutomateDesktop'
        'Microsoft.Todos'
        'Microsoft.Windows.DevHome'
        'Microsoft.WindowsAlarms'
        'Microsoft.WindowsFeedbackHub'
        'Microsoft.WindowsMaps'
        'Microsoft.WindowsSoundRecorder'
        'Microsoft.YourPhone'
        'Microsoft.ZuneVideo'
        'MicrosoftCorporationII.QuickAssist'
        'king.com.*'
        'SpotifyAB.SpotifyMusic'
        'Disney.37853FC22B2CE'
        'Facebook.Facebook'
        'BytedancePte.Ltd.TikTok'
    )
    $installed = @(Get-AppxPackage -AllUsers)
    $provisioned = @(Get-AppxProvisionedPackage -Online)
    foreach ($pattern in $apps) {
        foreach ($package in ($installed | Where-Object Name -like $pattern)) {
            try {
                Remove-AppxPackage -Package $package.PackageFullName -AllUsers -ErrorAction Stop
                Write-Host "  removed $($package.Name)"
            } catch {
                Write-Warning "Could not remove $($package.Name): $($_.Exception.Message)"
            }
        }
        foreach ($package in ($provisioned | Where-Object DisplayName -like $pattern)) {
            Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -ErrorAction SilentlyContinue | Out-Null
        }
    }
}

#==============================================================================
Invoke-Step packages {
    # One failing package (removed from winget, hash mismatch) must not stop
    # the remaining steps; winget lists the failed units itself.
    try {
        Invoke-Native winget @('configure', '--file', (Join-Path $PSScriptRoot 'configuration.winget'),
            '--accept-configuration-agreements', '--disable-interactivity')
    } catch {
        Write-Warning "winget configure reported failures (see above): $($_.Exception.Message)"
    }
    Update-SessionPath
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
Invoke-Step modules {
    # PSResourceGet comes with PowerShell 7.4+. PowerShell 7 and Windows
    # PowerShell 5.1 use different user module folders, so the modules are
    # installed for 7 and saved into the 5.1 folder as well.
    $pwsh = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (-not (Test-Path $pwsh)) {
        Write-Warning 'PowerShell 7 not installed yet; modules skipped (run setup.ps1 -Skip debloat,packages again).'
        return
    }
    $ps5Modules = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Modules'
    New-Item -ItemType Directory -Path $ps5Modules -Force | Out-Null
    $command = @(
        '$ErrorActionPreference = "Stop"',
        '$names = "PSWindowsUpdate", "PSFzf"',
        'Install-PSResource -Name $names -Scope CurrentUser -TrustRepository',
        ('Save-PSResource -Name $names -TrustRepository -Path "' + $ps5Modules + '"')
    ) -join '; '
    Invoke-Native $pwsh @('-NoProfile', '-NonInteractive', '-Command', $command)
}

#==============================================================================
Invoke-Step vscode {
    Update-SessionPath
    if (-not (Test-Command code)) { Write-Warning 'VS Code not found; extensions skipped.'; return }
    $extensions = @(
        'amazonwebservices.aws-toolkit-vscode'
        'christian-kohler.path-intellisense'
        'DavidAnson.vscode-markdownlint'
        'EditorConfig.EditorConfig'
        'GitHub.copilot-chat'
        'github.vscode-github-actions'
        'GitHub.vscode-pull-request-github'
        'GitHub.remotehub'
        'Gruntfuggly.todo-tree'
        'mechatroner.rainbow-csv'
        'ms-dotnettools.vscode-dotnet-runtime'
        'ms-vscode-remote.remote-ssh'
        'ms-vscode-remote.remote-ssh-edit'
        'ms-vscode-remote.remote-wsl'
        'ms-vscode.remote-explorer'
        'ms-vscode.remote-repositories'
        'redhat.vscode-yaml'
        'usernamehw.errorlens'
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

    $wslConfig = Join-Path $env:USERPROFILE '.wslconfig'
    if (Test-Path -LiteralPath $wslConfig) {
        Write-Host "  $wslConfig exists, left unchanged (recommended keys: see README)"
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

    $distro = 'Ubuntu-26.04'
    $installedDistros = (wsl.exe --list --quiet 2>$null) -replace "`0", '' | Where-Object { $_ }
    if ($installedDistros -contains $distro) {
        Write-Host "  $distro already installed"
    } elseif ($script:restartNeeded) {
        Write-Host "  After the restart: wsl --install -d $distro"
    } else {
        # --no-launch: the user account is created on first start, not here.
        Invoke-Native wsl.exe @('--install', '--distribution', $distro, '--no-launch')
        Write-Host "  $distro installed. First start creates your Linux user, then run inside it:"
        Write-Host '    git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles'
        Write-Host '    ~/.local/share/dotfiles/linux/setup/ubuntu.sh'
    }
}

#==============================================================================
Invoke-Step profile {
    # -Release: switch the clone to the newest signed release; without it the
    # clone stays on its branch and never updates itself.
    & (Join-Path $PSScriptRoot 'install.ps1') -Release
}

Write-Status 'Setup finished.' -Color Green
if ($restartNeeded -and -not $NoRestart) {
    $answer = Read-Host 'A restart is needed to finish WSL. Restart now? (y/n)'
    if ($answer -eq 'y') { Restart-Computer }
}
