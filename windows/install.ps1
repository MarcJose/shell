#Requires -Version 5.1
<#
.SYNOPSIS
    Links the PowerShell profile into this clone (no admin rights needed).

.DESCRIPTION
    Writes a small loader into the profile of PowerShell 7 and Windows
    PowerShell 5.1 that dot-sources windows\profile.ps1 from this clone. A
    loader instead of a symlink: symlinks need admin or developer mode, and
    Documents may be redirected to OneDrive.

    Existing profiles that are not a loader are backed up to
    %LOCALAPPDATA%\dotfiles\backup\<date>\ first. Running it again changes
    nothing. Also adds configs\git\config to the global Git config via
    include.path.

.PARAMETER Release
    Switch the clone to the newest signed release (windows\update.ps1 -First).

.PARAMETER Quiet
    Only print errors (used by update.ps1).
#>
param(
    [switch]$Release,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

function Say([string]$Message) { if (-not $Quiet) { Write-Status $Message } }

$profileScript = Join-Path $DotfilesDir 'windows\profile.ps1'
$marker = '# dotfiles-loader'
# Relative to $HOME where possible: with Documents synced by OneDrive the
# loader reaches other machines, whose user folder may be named differently.
$homePrefix = $HOME.TrimEnd('\') + '\'
if ($profileScript.StartsWith($homePrefix, [StringComparison]::OrdinalIgnoreCase)) {
    $relative = $profileScript.Substring($homePrefix.Length) -replace "'", "''"
    $loadLine = ". (Join-Path `$HOME '$relative')"
} else {
    $loadLine = ". '$($profileScript -replace "'", "''")'"
}
$loader = @"
$marker (written by windows\install.ps1; edit Microsoft.PowerShell_profile.local.ps1 instead)
$loadLine
"@

$backupDir = Join-Path $StateDir ("backup\" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$paths = Get-ProfilePaths
foreach ($target in @($paths.PS7, $paths.PS5)) {
    if (Test-Path -LiteralPath $target) {
        $item = Get-Item -LiteralPath $target -Force
        $current = if ($item.LinkType) { '' } else { [IO.File]::ReadAllText($target) }
        if ($current.Trim() -eq $loader.Trim()) { continue }
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        $edition = Split-Path -Leaf (Split-Path -Parent $target)
        Move-Item -LiteralPath $target -Destination (Join-Path $backupDir "$edition-$($item.Name)") -Force
        Say "Backed up $target -> $backupDir"
    }
    # With BOM: Windows PowerShell 5.1 reads files without BOM as ANSI and
    # would mangle a path with umlauts.
    Write-Utf8File -Path $target -Content ($loader + "`r`n") -Bom
    Say "Profile loader: $target"

    # Machine-specific additions, never overwritten.
    $local = Join-Path (Split-Path -Parent $target) 'Microsoft.PowerShell_profile.local.ps1'
    if (-not (Test-Path -LiteralPath $local)) {
        Write-Utf8File -Path $local -Content (@(
            '# Local PowerShell profile additions (not part of the repository).',
            '# Examples:',
            '#   $env:MY_VAR = "value"',
            '#   $DotfilesWelcome = $false      # hide the start message',
            '#   $DotfilesAutoUpdate = $false   # no update check at start',
            ''
        ) -join "`r`n")
        Say "Local profile template: $local"
    }
}

# Shared Git settings, like on Linux (personal [user] stays in ~\.gitconfig).
if (Test-Command git) {
    $gitInclude = (Join-Path $DotfilesDir 'configs\git\config') -replace '\\', '/'
    $includes = @(git config --global --get-all include.path 2>$null)
    if ($includes -notcontains $gitInclude) {
        Invoke-Native git @('config', '--global', '--add', 'include.path', $gitInclude)
        Say "Git: include.path = $gitInclude"
    }
}

if ($Release) {
    Say 'Trust anchor for updates (compare with the fingerprint in the README):'
    Get-Content (Join-Path $DotfilesDir 'keys\allowed-fingerprints') |
        Where-Object { $_ -and -not $_.StartsWith('#') } |
        ForEach-Object { Say "  $_" }
    & (Join-Path $PSScriptRoot 'update.ps1') -First
}

Say 'Done. Open a new PowerShell window.'
