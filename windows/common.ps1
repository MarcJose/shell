# Shared helpers for setup.ps1, user.ps1, install.ps1 and update.ps1.
# Works in Windows PowerShell 5.1 and PowerShell 7. ASCII only: 5.1 reads
# files without BOM as ANSI.

Set-StrictMode -Version 3.0

$script:DotfilesDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script:StateDir = Join-Path $env:LOCALAPPDATA 'dotfiles'

function Write-Status {
    param([string]$Message, [ConsoleColor]$Color = 'Cyan')
    Write-Host ">>> $Message" -ForegroundColor $Color
}

function Test-Admin {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-Command {
    param([Parameter(Mandatory)][string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

# Run a native program and fail on a non-zero exit code. try/catch does not
# see exit codes of native programs, $ErrorActionPreference does not either.
function Invoke-Native {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [int[]]$AllowedExitCodes = @(0)
    )
    # Local: Windows PowerShell 5.1 would stop on any stderr line of the program.
    $ErrorActionPreference = 'Continue'
    & $FilePath @ArgumentList
    if ($AllowedExitCodes -notcontains $LASTEXITCODE) {
        throw "$FilePath $($ArgumentList -join ' ') failed with exit code $LASTEXITCODE"
    }
}

# UTF-8 without BOM in both PowerShell versions (Out-File/Set-Content in 5.1
# write UTF-16 or ANSI; WSL ignores a .wslconfig in UTF-16).
function Write-Utf8File {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Content, [switch]$Bom)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText($Path, $Content, (New-Object Text.UTF8Encoding([bool]$Bom)))
}

# Profile paths of both PowerShell editions. Documents may be redirected
# (OneDrive), so ask the shell instead of assuming $HOME\Documents.
function Get-ProfilePaths {
    $documents = [Environment]::GetFolderPath('MyDocuments')
    return [PSCustomObject]@{
        PS7 = Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1'
        PS5 = Join-Path $documents 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'
    }
}

# Native gpg.exe from GnuPG.GnuPG (not the MSYS build inside Git, which does
# not understand Windows paths in GNUPGHOME).
function Get-GpgPath {
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'GnuPG\bin\gpg.exe'),
        (Join-Path $env:ProgramFiles 'GnuPG\bin\gpg.exe')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path $candidate)) { return $candidate }
    }
    $cmd = Get-Command gpg.exe -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -notmatch '\\Git\\usr\\bin\\') { return $cmd.Source }
    return $null
}

function Update-SessionPath {
    $env:Path = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User')
    ) -join ';'
}

# Run one named setup step. A failing step is reported and remembered, the
# following ones still run. The calling script provides $Skip.
$script:FailedSteps = @()
function Invoke-Step {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][scriptblock]$Body)
    if ($Skip -contains $Name) { Write-Status "Skipping $Name" -Color DarkGray; return }
    Write-Status "Step: $Name" -Color Yellow
    try {
        & $Body
    } catch {
        Write-Warning "Step $Name failed: $($_.Exception.Message)"
        $script:FailedSteps += $Name
    }
}
