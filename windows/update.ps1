#Requires -Version 5.1
<#
.SYNOPSIS
    Updates the dotfiles to the newest signed release (same rules as linux/update.sh).

.DESCRIPTION
    Switches only to a tag v* that is signed with a key from
    keys\allowed-fingerprints and builds on the installed release. The key and
    the list come from the installed, already verified checkout, never from
    what was just downloaded.

    Skipped when the clone is not a release checkout (on a branch instead of
    detached on a v* tag, or with local changes): that is a development clone.

.PARAMETER Now
    Check and update, with output.
.PARAMETER Auto
    Like -Now, but silent and at most once per boot; results are shown as a
    notice in the next PowerShell window (see windows\profile.ps1).
.PARAMETER First
    First switch of a fresh clone to a release (from install.ps1 -Release).
    Trusts the key inside the clone, so compare the fingerprint first.
#>
param(
    [switch]$Now,
    [switch]$Auto,
    [switch]$First
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')

if (@($Now, $Auto, $First | Where-Object { $_ }).Count -ne 1) {
    throw 'Use exactly one of -Now, -Auto, -First.'
}

New-Item -ItemType Directory -Path $StateDir -Force | Out-Null
$logFile = Join-Path $StateDir 'update.log'
$noticeFile = Join-Path $StateDir 'notice'

function Write-Log([string]$Message) {
    Add-Content -LiteralPath $logFile -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message)
    if (-not $Auto) { Write-Host $Message }
}

# Message for the next interactive shell, plus log.
function Write-Notice([string]$Message) {
    Write-Log $Message
    if ($Auto) { Add-Content -LiteralPath $noticeFile -Value "[dotfiles] $Message" }
}

# Windows PowerShell 5.1 turns stderr of native programs into errors and
# stops on them under $ErrorActionPreference = 'Stop'; exit codes decide here.
function Invoke-Git {
    $ErrorActionPreference = 'Continue'
    $output = & git -C $DotfilesDir @args 2>&1
    return [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = @($output | ForEach-Object { "$_" }) }
}

# Only one run at a time, even if many windows open at once.
$mutex = New-Object Threading.Mutex($false, 'Local\dotfiles-update')
if (-not $mutex.WaitOne(0)) { exit 0 }
try {
    if ($Auto) {
        $bootTime = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
        $bootFile = Join-Path $StateDir 'last-boot'
        if ((Test-Path $bootFile) -and ((Get-Content $bootFile -Raw).Trim() -eq $bootTime)) {
            # Touch it: the profile compares the file time with an estimated boot
            # time and would otherwise start this script in every new window.
            (Get-Item -LiteralPath $bootFile).LastWriteTime = Get-Date
            exit 0
        }
        # Remember first: without network it is not retried during this boot.
        Set-Content -LiteralPath $bootFile -Value $bootTime
    }

    if (-not (Test-Command git)) { Write-Log 'git not found, no update.'; exit 0 }

    #--- Release checkout only ---------------------------------------------------
    $describe = Invoke-Git describe --exact-match --tags --match 'v*' HEAD
    $currentTag = if ($describe.ExitCode -eq 0) { $describe.Output | Select-Object -First 1 } else { '' }
    $onBranch = (Invoke-Git symbolic-ref -q HEAD).ExitCode -eq 0
    if (-not $First -and (-not $currentTag -or $onBranch)) {
        Write-Log 'Not a release checkout (branch instead of tag v*), no update.'
        exit 0
    }
    # First switch from a branch: check out even if the branch already sits
    # exactly on the newest tag, otherwise the clone stays on the branch.
    if ($First -and $onBranch) { $currentTag = '' }
    $status = Invoke-Git status --porcelain --untracked-files=no
    if ($status.ExitCode -ne 0) {
        # E.g. "dubious ownership" when the clone was made in an elevated window.
        Write-Notice ("git status failed in ${DotfilesDir}: " + ($status.Output -join ' '))
        exit 1
    }
    if ($status.Output.Count -gt 0) {
        Write-Notice "Local changes in $DotfilesDir, update to a new release skipped."
        exit 0
    }

    #--- Fetch tags only ------------------------------------------------------------
    $fetch = Invoke-Git -c credential.interactive=never -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 `
        fetch --quiet --force --no-write-fetch-head origin '+refs/tags/v*:refs/tags/v*'
    if ($fetch.ExitCode -ne 0) {
        Write-Log ("Fetching tags failed (offline?): " + ($fetch.Output -join ' '))
        exit 0
    }

    $latestTag = (Invoke-Git tag --list 'v*' --sort=-v:refname).Output | Select-Object -First 1
    if (-not $latestTag) { Write-Log 'There is no release (tag v*) yet.'; exit 0 }
    if ($latestTag -eq $currentTag) { Write-Log "Up to date: $currentTag"; exit 0 }

    # Forward only: the new release must build on the installed one.
    if ($currentTag -and (Invoke-Git merge-base --is-ancestor HEAD "$latestTag^{commit}").ExitCode -ne 0) {
        Write-Notice "WARNING: $latestTag does not build on $currentTag, not installed."
        exit 1
    }

    #--- Verify signature ------------------------------------------------------------
    $gpg = Get-GpgPath
    if (-not $gpg) {
        Write-Notice 'WARNING: GnuPG (GnuPG.GnuPG) not found, cannot verify releases. Not updated.'
        exit 1
    }
    # Own, empty keyring: only the bundled key counts.
    $gnupgHome = Join-Path ([IO.Path]::GetTempPath()) ("dotfiles-gnupg-" + [Guid]::NewGuid())
    New-Item -ItemType Directory -Path $gnupgHome | Out-Null
    $savedGnupgHome = $env:GNUPGHOME
    $ErrorActionPreference = 'Continue'
    try {
        $env:GNUPGHOME = $gnupgHome
        & $gpg --batch --quiet --import (Join-Path $DotfilesDir 'keys\dotfiles-signing-key.asc') 2>$null | Out-Null
        $verify = Invoke-Git -c gpg.format=openpgp -c "gpg.program=$($gpg -replace '\\', '/')" verify-tag --raw $latestTag
    }
    finally {
        $env:GNUPGHOME = $savedGnupgHome
        & (Join-Path (Split-Path $gpg) 'gpgconf.exe') --homedir $gnupgHome --kill all 2>$null | Out-Null
        Remove-Item -LiteralPath $gnupgHome -Recurse -Force -ErrorAction SilentlyContinue
        $ErrorActionPreference = 'Stop'
    }
    if ($verify.ExitCode -ne 0) {
        Write-Notice "WARNING: signature of $latestTag invalid or missing, not installed."
        exit 1
    }

    # VALIDSIG <subkey> ... <primary key> (12th field)
    $signer = $verify.Output | Where-Object { $_ -match '^\[GNUPG:\] VALIDSIG ' } |
        ForEach-Object { ($_ -split ' ')[11] } | Select-Object -First 1
    $allowed = Get-Content (Join-Path $DotfilesDir 'keys\allowed-fingerprints') |
        Where-Object { $_ -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim() }
    if (-not $signer -or $allowed -notcontains $signer) {
        Write-Notice "WARNING: $latestTag is signed with an unknown key ($signer), not installed."
        exit 1
    }
    if ($verify.Output | Where-Object { $_ -match '^\[GNUPG:\] (BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG|ERRSIG)' }) {
        Write-Notice "WARNING: signature of $latestTag expired or revoked, not installed."
        exit 1
    }

    #--- Switch and relink ------------------------------------------------------------
    $previous = if ($currentTag) { $currentTag } else { (Invoke-Git rev-parse --short HEAD).Output | Select-Object -First 1 }
    $checkout = Invoke-Git -c advice.detachedHead=false checkout --quiet $latestTag
    if ($checkout.ExitCode -ne 0) { throw ("git checkout failed: " + ($checkout.Output -join ' ')) }
    # From here on the new, verified version is active and may write new loaders.
    & (Join-Path $DotfilesDir 'windows\install.ps1') -Quiet
    Write-Notice "Updated: $previous -> $latestTag (signed by $signer). Open a new window."
}
catch {
    # In -Auto mode the hidden run would otherwise vanish without a trace.
    Write-Notice "ERROR during update: $($_.Exception.Message)"
    exit 1
}
finally {
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
