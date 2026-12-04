#Requires -Version 5.1
# Per-user setup. Run as the normal user, after install.ps1 ran as administrator
# and Windows was restarted.
param(
    [string]$Distribution = 'Ubuntu',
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
        winget install --exact --id $id --scope user --silent `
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
    }

    # Let the virtual disk give unused space back to Windows
    Write-Status "Enabling sparse virtual disk for $Distribution..."
    wsl --terminate $Distribution | Out-Null
    wsl --manage $Distribution --set-sparse true
    if ($LASTEXITCODE -ne 0) {
        Write-Status "Could not enable the sparse virtual disk (exit code $LASTEXITCODE)" -Color "Yellow"
    }
}

function Start-UserSetup {
    Write-Status "Starting user setup..." -Color "Yellow"

    try {
        Install-UserWingetPackages
        Set-SSHConfig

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
