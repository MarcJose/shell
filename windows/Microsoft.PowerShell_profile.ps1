# Switches machines with the old, self-updating profile to the new one.
#
# The old profile downloads this file from GitHub (branch main) once per boot
# and copies it over $PROFILE. In the next window it clones the repository to
# ~\.dotfiles, changes to the newest signed release and writes the new profile
# loader (windows\install.ps1), without any action by the user.
#
# If that is not possible (offline, no release yet, elevated window), only the
# personal additions in Microsoft.PowerShell_profile.local.ps1 are loaded and
# the next window tries again.

function Invoke-DotfilesMigration {
    $ErrorActionPreference = 'Stop'
    $clone = Join-Path $HOME '.dotfiles'
    $newProfile = Join-Path $clone 'windows\profile.ps1'
    # Only exists in a clone that this function made and did not finish.
    $marker = Join-Path $clone '.git\dotfiles-migration'

    # A clone made in an elevated window belongs to the Administrators group and
    # git refuses it later in normal windows.
    $identity = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host '[dotfiles] The switch to the new profile needs a normal (not elevated) window.' -ForegroundColor Yellow
        return $false
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Warning 'Dotfiles: git is missing, cannot switch to the new profile (winget install Git.Git).'
        return $false
    }

    # Git reports progress on stderr, which 5.1 would turn into errors.
    function Invoke-MigrationGit {
        $ErrorActionPreference = 'Continue'
        & git @args 2>&1 | ForEach-Object { "$_" } | Out-String | Write-Verbose
        return $LASTEXITCODE
    }

    # Another window may be switching right now; wait and use its result.
    $mutex = New-Object Threading.Mutex($false, 'Local\dotfiles-migration')
    $owned = $false
    try {
        try { $owned = $mutex.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $owned = $true }
        if (-not $owned) { return $false }

        if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $clone -Recurse -Force }
        if (Test-Path -LiteralPath $clone) {
            if (-not (Test-Path -LiteralPath $newProfile)) {
                Write-Warning "Dotfiles: $clone is not a clone of this repository, cannot switch to the new profile."
                return $false
            }
            # Finished by another window, or the user's own clone: only link it.
            & (Join-Path $clone 'windows\install.ps1') -Quiet | Out-Null
            return $true
        }

        Write-Host '[dotfiles] Switching to the new profile, once ...' -ForegroundColor Yellow
        $temp = "$clone.new"
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
        if ((Invoke-MigrationGit -c credential.interactive=never clone --quiet https://github.com/MarcJose/shell.git $temp) -ne 0) {
            throw 'git clone failed (offline?)'
        }
        New-Item -ItemType File -Path (Join-Path $temp '.git\dotfiles-migration') | Out-Null
        Move-Item -LiteralPath $temp -Destination $clone

        # Verifies the signature, checks out the release and runs install.ps1.
        & (Join-Path $clone 'windows\update.ps1') -First | Out-Null
        # Also returns without a release or network. The clone is then still on
        # the branch and would never get updates, so it goes away again.
        if ((Invoke-MigrationGit -C $clone symbolic-ref -q HEAD) -eq 0) { throw 'no valid signed release found' }
        Remove-Item -LiteralPath $marker -Force
        Write-Host "[dotfiles] Done. Old profiles: $(Join-Path $env:LOCALAPPDATA 'dotfiles\backup')" -ForegroundColor Yellow
        return $true
    } catch {
        Write-Warning "Dotfiles: switch to the new profile postponed, the next window tries again: $($_.Exception.Message)"
        if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $clone -Recurse -Force -ErrorAction SilentlyContinue }
        return $false
    } finally {
        if ($owned) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

# One-shot calls (powershell -Command ..., also from sshd) must stay silent.
$dotfilesArgs = [Environment]::GetCommandLineArgs()
$dotfilesOneShot = ($dotfilesArgs -match '^[-/](c|command|f|file|e|ec|encodedcommand|noni\w*)$') -and
    -not ($dotfilesArgs -match '^[-/]noe\w*$')
$dotfilesSwitched = (-not $dotfilesOneShot) -and (Invoke-DotfilesMigration)
Remove-Item Function:\Invoke-DotfilesMigration
Remove-Variable dotfilesArgs, dotfilesOneShot

if ($dotfilesSwitched) {
    Remove-Variable dotfilesSwitched
    . (Join-Path $HOME '.dotfiles\windows\profile.ps1')
} else {
    Remove-Variable dotfilesSwitched
    # The new profile above loads this file itself.
    $dotfilesLocal = Join-Path (Split-Path -Parent $PROFILE) 'Microsoft.PowerShell_profile.local.ps1'
    if (Test-Path -LiteralPath $dotfilesLocal) {
        try { . $dotfilesLocal } catch { Write-Warning "Dotfiles: $dotfilesLocal failed: $_" }
    }
    Remove-Variable dotfilesLocal
}
