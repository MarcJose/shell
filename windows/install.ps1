#Requires -Version 5.1
param(
    [switch]$CreateSymLink,
    [switch]$Force,
    [switch]$CreateLocalProfile,
    [switch]$SkipPackageManagers,
    [switch]$SkipPackages,
    [switch]$SkipWSL,
    [switch]$SkipBloatwareRemoval
)

$ErrorActionPreference = 'Stop'
$GITHUB_REPO_URL = "https://raw.githubusercontent.com/MarcJose/shell/main/windows/Microsoft.PowerShell_profile.ps1"

function Write-Status {
    param(
        [string]$Message,
        [string]$Color = 'Cyan'
    )
    Write-Host ">>> $Message" -ForegroundColor $Color
}

function Test-AdminPrivileges {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]$identity
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Remove-DefaultBloat {
    $apps = @(
        "Microsoft.549981C3F5F10"
        "Microsoft.3DBuilder"
        "Microsoft.Appconnector"
        "Microsoft.BingFinance"
        "Microsoft.BingNews"
        "Microsoft.BingSports"
        "Microsoft.BingTranslator"
        "Microsoft.BingWeather"
        "Microsoft.FreshPaint"
        "Microsoft.GamingServices"
        "Microsoft.Microsoft3DViewer"
        "Microsoft.MicrosoftPowerBIForWindows"
        "Microsoft.MicrosoftSolitaireCollection"
        "Microsoft.MicrosoftStickyNotes"
        "Microsoft.MinecraftUWP"
        "Microsoft.NetworkSpeedTest"
        "Microsoft.People"
        "Microsoft.Print3D"
        "Microsoft.SkypeApp"
        "Microsoft.Wallet"
        "Microsoft.WindowsAlarms"
        "microsoft.windowscommunicationsapps"
        "Microsoft.WindowsMaps"
        "Microsoft.WindowsPhone"
        "Microsoft.WindowsSoundRecorder"
        "Microsoft.Xbox.TCUI"
        "Microsoft.XboxApp"
        "Microsoft.XboxGameOverlay"
        "Microsoft.XboxGamingOverlay"
        "Microsoft.XboxSpeechToTextOverlay"
        "Microsoft.YourPhone"
        "Microsoft.ZuneMusic"
        "Microsoft.ZuneVideo"
        "Microsoft.CommsPhone"
        "Microsoft.ConnectivityStore"
        "Microsoft.GetHelp"
        "Microsoft.Getstarted"
        "Microsoft.Messaging"
        "Microsoft.OneConnect"
        "Microsoft.WindowsFeedbackHub"
        "Microsoft.BingFoodAndDrink"
        "Microsoft.BingHealthAndFitness"
        "Microsoft.BingTravel"
        "Microsoft.WindowsReadingList"
        "Microsoft.MixedReality.Portal"
        "Microsoft.ScreenSketch"
        "2FE3CB00.PicsArt-PhotoStudio"
        "46928bounde.EclipseManager"
        "4DF9E0F8.Netflix"
        "613EBCEA.PolarrPhotoEditorAcademicEdition"
        "6Wunderkinder.Wunderlist"
        "7EE7776C.LinkedInforWindows"
        "89006A2E.AutodeskSketchBook"
        "9E2F88E3.Twitter"
        "A278AB0D.DisneyMagicKingdoms"
        "A278AB0D.MarchofEmpires"
        "ActiproSoftwareLLC.562882FEEB491"
        "CAF9E577.Plex"
        "ClearChannelRadioDigital.iHeartRadio"
        "D52A8D61.FarmVille2CountryEscape"
        "D5EA27B7.Duolingo-LearnLanguagesforFree"
        "DB6EA5DB.CyberLinkMediaSuiteEssentials"
        "DolbyLaboratories.DolbyAccess"
        "Drawboard.DrawboardPDF"
        "Facebook.Facebook"
        "Fitbit.FitbitCoach"
        "Flipboard.Flipboard"
        "GAMELOFTSA.Asphalt8Airborne"
        "KeeperSecurityInc.Keeper"
        "NORDCURRENT.COOKINGFEVER"
        "PandoraMediaInc.29680B314EFC2"
        "Playtika.CaesarsSlotsFreeCasino"
        "ShazamEntertainmentLtd.Shazam"
        "SlingTVLLC.SlingTV"
        "SpotifyAB.SpotifyMusic"
        "TheNewYorkTimes.NYTCrossword"
        "ThumbmunkeysLtd.PhototasticCollage"
        "TuneIn.TuneInRadio"
        "WinZipComputing.WinZipUniversal"
        "XINGAG.XING"
        "flaregamesGmbH.RoyalRevolt2"
        "king.com.*"
        "king.com.BubbleWitch3Saga"
        "king.com.CandyCrushSaga"
        "king.com.CandyCrushSodaSaga"
        "Microsoft.Advertising.Xaml"
    )

    Write-Status "Removing bloat packages..." -Color "Yellow"
    foreach ($app in $apps) {
        try {
            Get-AppxPackage -Name $app -AllUsers | Remove-AppxPackage -AllUsers
            Get-AppXProvisionedPackage -Online | Where-Object DisplayName -Like $app | Remove-AppxProvisionedPackage -Online
            $appPath = "$Env:LOCALAPPDATA\Packages\$app*"
            Remove-Item $appPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        catch {
            Write-Status "Failed to remove bloat package '$app': $_" -Color "Red"
        }
    }
}

function Install-NPipeRelay {
    try {
        Write-Status "Installing npiperelay..." -Color "Yellow"

        $url = "https://github.com/jstarks/npiperelay/releases/latest/download/npiperelay_windows_amd64.zip"
        $DestinationFolder = "C:\Program Files\npiperelay"
        $Temp = $env:TEMP

        if (-not (Test-Path $DestinationFolder)) {
            New-Item -ItemType Directory -Path $DestinationFolder | Out-Null
        }

        Invoke-WebRequest -Uri $url -OutFile "$Temp\npiperelay.zip"
        Expand-Archive -Path "$Temp\npiperelay.zip" -DestinationPath $DestinationFolder -Force
        Remove-Item -Path "$Temp\npiperelay.zip" -Force

        Write-Status "npiperelay installed successfully" -Color "Green"
    }
    catch {
        Write-Status "Failed to install npiperelay: $_" -Color "Red"
    }
}

function Install-WinGet {
    Write-Status "Checking WinGet installation..."

    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Status "WinGet is already installed" -Color "Green"
        return
    }

    try {
        Write-Status "Installing WinGet..."

        # Check Windows version (requires Windows 10 1809 or later)
        $osVersion = [System.Environment]::OSVersion.Version
        if ($osVersion.Major -lt 10 -or ($osVersion.Major -eq 10 -and $osVersion.Build -lt 17763)) {
            throw "WinGet requires Windows 10 1809 or later"
        }

        # Install WinGet using the Microsoft Store app installer
        $hasPackageManager = Get-AppxPackage -Name "Microsoft.DesktopAppInstaller"

        if (-not $hasPackageManager) {
            # Download latest release from GitHub
            $releases = "https://api.github.com/repos/microsoft/winget-cli/releases/latest"
            $download = (Invoke-RestMethod -Uri $releases).assets |
                       Where-Object { $_.browser_download_url -like "*msixbundle" } |
                       Select-Object -First 1 -ExpandProperty browser_download_url

            $installer = Join-Path $env:TEMP "winget.msixbundle"
            Invoke-WebRequest -Uri $download -OutFile $installer

            # Install the package
            Add-AppxPackage -Path $installer
            Remove-Item $installer -Force
        }

        # Verify installation
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Write-Status "WinGet installed successfully" -Color "Green"
        } else {
            throw "WinGet installation failed verification"
        }
    }
    catch {
        Write-Status "Failed to install WinGet: $_" -Color "Red"
    }
}

function Install-WingetPackages {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Status "WinGet not found. Skipping package installation." -Color "Red"
        return
    }

    Write-Status "Installing Winget packages..." -Color "Yellow"

    # Installed for all users. Git.Git already ships Git LFS.
    $machinePackages = @(
        '7zip.7zip',
        'Adobe.Acrobat.Reader.64-bit',
        'AGWA.git-crypt',
        'Amazon.Corretto.25.JDK',
        'Brave.Brave',
        'Docker.DockerDesktop',
        'Git.Git',
        'GitHub.CopilotApp',
        'GitHub.cli',
        'junegunn.fzf',
        'KeePassXCTeam.KeePassXC',
        'Microsoft.OpenSSH.Preview',
        'Microsoft.PowerShell',
        'Microsoft.PowerToys',
        'Microsoft.VisualStudioCode',
        'Notepad++.Notepad++',
        'OpenJS.NodeJS.LTS',
        'VideoLAN.VLC'
    )

    # These manifests declare no install scope, so --scope would find no installer
    $unscopedPackages = @(
        'DEVCOM.JetBrainsMonoNerdFont',
        'GnuPG.GnuPG'
    )

    $packages = @($machinePackages | ForEach-Object { @{ Id = $_; Scope = 'machine' } }) +
                @($unscopedPackages | ForEach-Object { @{ Id = $_; Scope = $null } })

    $failed = @()
    foreach ($package in $packages) {
        Write-Status "Installing $($package.Id)..."
        $wingetArgs = @('install', '--exact', '--id', $package.Id, '--silent',
                        '--accept-source-agreements', '--accept-package-agreements', '--disable-interactivity')
        if ($package.Scope) {
            $wingetArgs += @('--scope', $package.Scope)
        }
        winget @wingetArgs

        # 0x8A15002B: no newer version available, 0x8A150061: already installed
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 0x8A15002B -and $LASTEXITCODE -ne 0x8A150061) {
            $failed += '{0} (0x{1:X8})' -f $package.Id, $LASTEXITCODE
        }
    }

    if ($failed.Count -gt 0) {
        Write-Status "Failed to install: $($failed -join ', ')" -Color "Red"
    } else {
        Write-Status "Winget packages installed successfully" -Color "Green"
    }
}

function Remove-InboxOpenSSHClient {
    # The OpenSSH 9.5 client shipped with Windows rejects the mlkem768x25519-sha256
    # KexAlgorithms that user.ps1 writes to ~/.ssh/config. Microsoft.OpenSSH.Preview
    # from winget replaces it.
    try {
        $client = Get-WindowsCapability -Online -Name 'OpenSSH.Client*' | Where-Object State -eq 'Installed'
        if (-not $client) {
            Write-Status "Inbox OpenSSH client is not installed" -Color "Green"
            return
        }

        Write-Status "Removing inbox OpenSSH client ($($client.Name))..." -Color "Yellow"
        Remove-WindowsCapability -Online -Name $client.Name | Out-Null

        # The inbox client and the winget package register the same ssh-agent service.
        # If the package was already installed, reinstall it so its services are registered again.
        if (Test-Path "$env:ProgramFiles\OpenSSH\ssh.exe") {
            Write-Status "Reinstalling Microsoft.OpenSSH.Preview to restore its services..."
            winget install --exact --id Microsoft.OpenSSH.Preview --scope machine --force --silent `
                --accept-source-agreements --accept-package-agreements --disable-interactivity
            if ($LASTEXITCODE -ne 0) {
                Write-Status ("Reinstalling Microsoft.OpenSSH.Preview failed (0x{0:X8})" -f $LASTEXITCODE) -Color "Red"
            }
        }

        Write-Status "Inbox OpenSSH client removed" -Color "Green"
    }
    catch {
        Write-Status "Failed to remove inbox OpenSSH client: $_" -Color "Red"
    }
}

function Enable-PostQuantumTls {
    # Schannel (system TLS), not SSH: prefer the hybrid post-quantum key exchange
    $curve = 'X25519_MLKEM768'

    try {
        # Get-TlsEccCurve returns the whole list as one object; ForEach-Object unrolls it
        $curves = @(Get-TlsEccCurve | ForEach-Object { $_ })
        if ($curves.Count -gt 0 -and $curves[0] -eq $curve) {
            Write-Status "$curve is already the preferred TLS curve" -Color "Green"
            return
        }

        Write-Status "Making $curve the preferred TLS curve..."
        Enable-TlsEccCurve -Name $curve -Position 0
        Write-Status "$curve enabled. Takes effect after a restart." -Color "Green"
    }
    catch {
        # Older Windows builds do not know the curve
        Write-Status "Failed to enable $curve : $_" -Color "Red"
    }
}

function Enable-WSL {
    Write-Status "Enabling WSL..." -Color "Yellow"

    # Enables the Windows features WSL needs; the distribution is installed by user.ps1
    wsl --install --no-distribution
    if ($LASTEXITCODE -ne 0) {
        Write-Status "Failed to enable WSL (exit code $LASTEXITCODE)" -Color "Red"
        return
    }

    Write-Status "WSL enabled. A restart is required before running user.ps1." -Color "Green"
}

function Get-PowerShellPaths {
    $shell = New-Object -ComObject Shell.Application
    try {
        $documents = $shell.Namespace('shell:Personal').Self.Path

        return @{
            PS5 = @{
                Directory = Join-Path $documents "WindowsPowerShell"
                Profile = Join-Path $documents "WindowsPowerShell\Microsoft.PowerShell_profile.ps1"
            }
            PS7 = @{
                Directory = Join-Path $documents "PowerShell"
                Profile = Join-Path $documents "PowerShell\Microsoft.PowerShell_profile.ps1"
            }
            DocumentsPath = $documents
        }
    }
    finally {
        [System.Runtime.Interopservices.Marshal]::ReleaseComObject($shell) | Out-Null
    }
}

function New-LocalProfileTemplate {
    param([string]$Path)

    if (Test-Path $Path) {
        Write-Warning "Local profile already exists at: $Path"
        return
    }

    $template = @'
# Local PowerShell Profile Customizations
# This file won't be overwritten by updates from the repository

# Example: Custom environment variables
# $env:MY_CUSTOM_VAR = "my-value"

# Example: Custom aliases
# Set-Alias -Name myalias -Value MyFunction

# Example: Custom prompt modifications
# function Prompt {
#     $original = $global:Prompt
#     "$env:COMPUTERNAME $original"
# }

# Example: Custom functions
# function My-CustomFunction {
#     Write-Host "This is my custom function"
# }

Write-Host "Loaded local profile customizations"
'@
    # Out-File -Encoding utf8NoBOM does not exist in Windows PowerShell 5.1
    [System.IO.File]::WriteAllText($Path, $template, (New-Object System.Text.UTF8Encoding $false))

    Write-Host "Created local profile template at: $Path"
}

function Install-PowerShellProfile {
    $tempFile = Join-Path $env:TEMP "Microsoft.PowerShell_profile.ps1"

    try {
        Write-Status "Starting PowerShell profile installation..." -Color "Yellow"

        # Get profile paths
        $paths = Get-PowerShellPaths
        Write-Status "Documents folder located at: $($paths.DocumentsPath)"

        # Create directories
        @($paths.PS5.Directory, $paths.PS7.Directory) | ForEach-Object {
            if (-not (Test-Path $_)) {
                Write-Status "Creating directory: $_"
                New-Item -Type Directory -Path $_ -Force | Out-Null
            }
        }

        # Download profile
        Write-Status "Downloading profile from GitHub..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri $GITHUB_REPO_URL -OutFile $tempFile

        # Deploy profile
        if ($CreateSymLink) {
            Write-Status "Deploying with symbolic link..."

            # Deploy to PS7 location
            if (Test-Path $paths.PS7.Profile) {
                if ($Force) {
                    Remove-Item $paths.PS7.Profile -Force
                } else {
                    throw "PowerShell 7 profile already exists. Use -Force to overwrite."
                }
            }
            Copy-Item -Path $tempFile -Destination $paths.PS7.Profile -Force
            Unblock-File -Path $paths.PS7.Profile

            # Create symlink for PS5
            if (Test-Path $paths.PS5.Profile) {
                if ($Force) {
                    Remove-Item $paths.PS5.Profile -Force
                } else {
                    throw "PowerShell 5 profile already exists. Use -Force to overwrite."
                }
            }
            New-Item -ItemType SymbolicLink -Path $paths.PS5.Profile -Target $paths.PS7.Profile
        } else {
            Write-Status "Deploying separate profiles..."
            Copy-Item -Path $tempFile -Destination $paths.PS5.Profile -Force
            Copy-Item -Path $tempFile -Destination $paths.PS7.Profile -Force

            Unblock-File -Path $paths.PS5.Profile
            Unblock-File -Path $paths.PS7.Profile
        }

        # Create local profile if requested
        if ($CreateLocalProfile) {
            @($paths.PS5.Directory, $paths.PS7.Directory) | ForEach-Object {
                $localProfile = Join-Path $_ "Microsoft.PowerShell_profile.local.ps1"
                if (-not (Test-Path $localProfile)) {
                    Write-Status "Creating local profile at: $localProfile"
                    New-LocalProfileTemplate -Path $localProfile
                }
            }
        }

        Write-Status "Installation completed successfully!" -Color "Green"
        Write-Status "PowerShell 5 profile: $($paths.PS5.Profile)"
        Write-Status "PowerShell 7 profile: $($paths.PS7.Profile)"
        Write-Status "Please restart PowerShell for changes to take effect."
    }
    catch {
        Write-Status "Installation failed: $_" -Color "Red"
    }
    finally {
        Remove-Item $tempFile -ErrorAction SilentlyContinue
    }
}

function Start-Install {
    # Machine-wide setup only; per-user steps live in user.ps1
    if (-not (Test-AdminPrivileges)) {
        Write-Status "install.ps1 must run as administrator. Run user.ps1 as your normal user afterwards." -Color "Red"
        return
    }

    if (-not $SkipBloatwareRemoval) {
        Remove-DefaultBloat
    } else {
        Write-Status "Skipping bloatware removal as requested" -Color "Yellow"
    }

    if (-not $SkipPackageManagers) {
        Install-WinGet
    }

    if (-not $SkipPackages) {
        # Before the packages, so Microsoft.OpenSSH.Preview registers ssh-agent afterwards
        Remove-InboxOpenSSHClient
        Install-WingetPackages
    }

    Install-NPipeRelay
    Enable-PostQuantumTls

    if (-not $SkipWSL) {
        Enable-WSL
    }

    Install-PowerShellProfile

    Write-Status "Next: restart Windows, then run user.ps1 as your normal user." -Color "Yellow"
    $restart = Read-Host "Restart now? (y/n)"
    if ($restart -eq 'y') {
        Restart-Computer -Force
    }
}

Start-Install
