# PowerShell profile (PowerShell 7 and Windows PowerShell 5.1)
#
# Loaded by the small loader that windows\install.ps1 writes into $PROFILE.
# Rules for this file:
#   - nothing is installed at start (user.ps1 does that), no network access
#     in the foreground,
#   - ASCII only: Windows PowerShell 5.1 reads files without BOM as ANSI,
#   - nothing that shadows a built-in Windows 11 command (sudo, edit).
# Machine-specific additions: Microsoft.PowerShell_profile.local.ps1 next
# to $PROFILE.

$DotfilesDir = Split-Path -Parent $PSScriptRoot
$DotfilesStateDir = Join-Path $env:LOCALAPPDATA 'dotfiles'
$DotfilesWelcome = $true
$DotfilesAutoUpdate = $true
$ProfileLocal = Join-Path (Split-Path -Parent $PROFILE) 'Microsoft.PowerShell_profile.local.ps1'

#==============================================================================
# Helpers
#==============================================================================
function Test-Admin {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-CommandExists {
    param([Parameter(Mandatory)][string]$Command)
    return [bool](Get-Command $Command -ErrorAction SilentlyContinue)
}

function Assert-Admin {
    if (-not (Test-Admin)) { throw 'Administrator privileges required. Start the shell as administrator or use sudo.' }
}

#==============================================================================
# PSReadLine, fzf, zoxide
#==============================================================================
if ($Host.Name -eq 'ConsoleHost' -and (Get-Module -ListAvailable -Name PSReadLine)) {
    Import-Module PSReadLine
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineOption -HistoryNoDuplicates
    if (-not [Console]::IsOutputRedirected -and $PSVersionTable.PSVersion.Major -ge 7) {
        Set-PSReadLineOption -PredictionSource History -PredictionViewStyle ListView
    }
}

# Ctrl+T files, Ctrl+R history, like fzf in zsh (module PSFzf from user.ps1).
if ((Test-CommandExists fzf) -and (Get-Module -ListAvailable -Name PSFzf)) {
    Import-Module PSFzf
    Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
}

# zoxide replaces cd, as in zsh.
if (Test-CommandExists zoxide) {
    Invoke-Expression (& { (zoxide init powershell --cmd cd | Out-String) })
}

#==============================================================================
# Prompt
#==============================================================================
# Same layout as the zsh prompt: [status][date][user][git]
# then the directory and an arrow on the next line.
function prompt {
    # Must be read first: every command below overwrites $?.
    $lastOk = $?
    $esc = [char]27
    $ok = [char]0x2714
    $fail = [char]0x2717
    $arrow = [char]0x2192

    $line = if ($lastOk) { "[$esc[32m$ok$esc[0m]" } else { "[$esc[31m$fail$esc[0m]" }
    $line += "[$esc[32m$(Get-Date -Format 'yyyy-MM-dd HH:mm')$esc[0m]"
    if (Test-Path variable:/PSDebugContext) {
        $line += "[$esc[31mdebug$esc[0m]"
    } elseif ($global:DotfilesIsAdmin) {
        $line += "[$esc[31madministrator$esc[0m]"
    } else {
        $line += "[$esc[32m$env:USERNAME$esc[0m]"
    }

    # One git call: branch and dirty state from porcelain v2.
    if ($global:DotfilesHasGit) {
        $status = git status --porcelain=v2 --branch 2>$null
        if ($LASTEXITCODE -eq 0 -and $status) {
            $head = ($status | Where-Object { $_ -like '# branch.head *' }) -replace '^# branch\.head ', ''
            if ($head -eq '(detached)') {
                $head = ($status | Where-Object { $_ -like '# branch.oid *' }) -replace '^# branch\.oid (.{7}).*', '$1'
            }
            $dirty = [bool]($status | Where-Object { -not $_.StartsWith('#') })
            $line += "[$esc[33m$head$esc[0m]"
            if ($dirty) { $line += "[$esc[31m*$esc[0m]" }
        }
        $global:LASTEXITCODE = 0
    }

    return "$line`n$esc[34m$($executionContext.SessionState.Path.CurrentLocation)$esc[0m`n$esc[32m$arrow$esc[0m "
}
$global:DotfilesIsAdmin = Test-Admin
$global:DotfilesHasGit = Test-CommandExists git

#==============================================================================
# Maintenance
#==============================================================================
# Windows Update (module PSWindowsUpdate), winget packages and PowerShell modules. Start it in a
# normal window: it asks for admin rights only for what belongs to the machine.
function Update-AllSoftware {
    if (Test-Admin) {
        Update-MachineSoftware
        Write-Warning 'Packages and modules of your user are left out, because winget cannot update some of them as administrator. Run Update-AllSoftware in a normal window for all of them.'
        return
    }

    # First as administrator, so that the installers of the machine do not ask one by one.
    $shell = (Get-Process -Id $PID).Path
    # sudo.exe stays in this window only in the modes 2 and 3; it can also be off (0) or open a new one (1).
    $sudo = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Sudo' -ErrorAction SilentlyContinue
    try {
        if ((Test-CommandExists sudo.exe) -and $sudo.Enabled -in 2, 3) {
            sudo.exe $shell -Command Update-MachineSoftware
        } else {
            # -NoExit: otherwise the window closes at the end, and nobody sees the result or an error.
            Write-Host 'Windows and the packages of the machine are updated in a new window. Close it when it is done, then the update goes on here.'
            Start-Process $shell -Verb RunAs -Wait -ArgumentList "-NoExit -Command `"Update-MachineSoftware; Write-Host 'Done. Close this window to go on with the packages of your user.' -ForegroundColor Green`""
        }
    } catch {
        Write-Warning "The part for the machine did not run: $($_.Exception.Message)"
    }

    if (Test-CommandExists winget) {
        # Without --scope user: that leaves out packages whose manifest does not name a scope.
        Write-Host 'Updating the remaining winget packages...'
        winget upgrade --all --silent --include-unknown --accept-source-agreements --accept-package-agreements
    }

    if (Test-CommandExists Update-PSResource) {
        Write-Host 'Updating PowerShell modules...'
        Update-PSResource -Scope CurrentUser -AcceptLicense -ErrorAction Continue
    }
}

# The part of Update-AllSoftware that needs admin rights.
function Update-MachineSoftware {
    Assert-Admin
    if (Get-Module -ListAvailable -Name PSWindowsUpdate) {
        Write-Host 'Checking for Windows updates...'
        Import-Module PSWindowsUpdate
        Install-WindowsUpdate -MicrosoftUpdate -AcceptAll -IgnoreReboot
    } else {
        Write-Warning 'PSWindowsUpdate missing (installed by windows\user.ps1); Windows Update skipped.'
    }

    if (Test-CommandExists winget) {
        Write-Host 'Updating winget packages of the machine...'
        winget upgrade --all --scope machine --silent --include-unknown --accept-source-agreements --accept-package-agreements
    }
}

# Clear temporary files and caches. The Windows Update download cache is only
# cleared with its services stopped; the update database (DataStore) stays.
function Clear-SystemCache {
    Assert-Admin
    $services = 'wuauserv', 'bits'
    Stop-Service -Name $services -Force -ErrorAction SilentlyContinue
    try {
        $paths = @(
            'C:\Windows\SoftwareDistribution\Download',
            'C:\Windows\Temp',
            $env:TEMP,
            (Join-Path $env:LOCALAPPDATA 'Microsoft\Terminal Server Client\Cache'),
            (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER'),
            (Join-Path $env:LOCALAPPDATA 'CrashDumps')
        ) | Select-Object -Unique
        foreach ($path in $paths) {
            if (-not (Test-Path -LiteralPath $path)) { continue }
            $failed = 0
            Get-ChildItem -LiteralPath $path -Force -ErrorAction SilentlyContinue | ForEach-Object {
                try { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop }
                catch { $failed++ }
            }
            if ($failed) { Write-Host "Cleared $path ($failed items in use)" } else { Write-Host "Cleared $path" }
        }
    }
    finally {
        Start-Service -Name $services -ErrorAction SilentlyContinue
    }
}

function Clear-DnsCache {
    Clear-DnsClientCache
    Write-Host 'DNS cache cleared.'
}

# Reload PATH from the registry into this session (nothing is written back).
function Update-SessionPath {
    $env:Path = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User')
    ) -join ';'
}
Set-Alias -Name Reload-Path -Value Update-SessionPath

# SMB: show, and switch off SMBv1. Switching SMBv1 on (insecure) and SMBv2 off
# (also disables SMBv3) were removed on purpose.
function Show-SMB {
    Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol, EnableSMB2Protocol
}

function Disable-SMB1 {
    Assert-Admin
    Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force
    Disable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol -NoRestart | Out-Null
    Write-Host 'SMBv1 disabled.'
}

#==============================================================================
# WSL
#==============================================================================
function Restart-Wsl {
    wsl.exe --shutdown
    # Store version of WSL runs as WSLService (LxssManager is the old inbox WSL).
    if (Test-Admin) { Restart-Service -Name WSLService -Force -ErrorAction SilentlyContinue }
    Write-Host 'WSL restarted (starts again on next use).'
}
function Stop-Wsl { wsl.exe --shutdown }
function Get-WslStatus { wsl.exe --status; wsl.exe --list --verbose }
Set-Alias -Name WSL-Restart -Value Restart-Wsl
Set-Alias -Name WSL-Shutdown -Value Stop-Wsl
Set-Alias -Name WSL-Status -Value Get-WslStatus

#==============================================================================
# Files, processes, network
#==============================================================================
function Get-DirectorySize {
    param([string]$Path = '.', [switch]$Recurse)
    $size = Get-ChildItem -LiteralPath $Path -File -Recurse:$Recurse -Force -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum
    [PSCustomObject]@{
        Path = (Resolve-Path -LiteralPath $Path).Path
        SizeMB = [math]::Round(($size.Sum / 1MB), 2)
        SizeGB = [math]::Round(($size.Sum / 1GB), 2)
        FileCount = $size.Count
    }
}

# Public IP on request only, over HTTPS.
function Get-NetworkInfo {
    [PSCustomObject]@{
        PublicIP = (Invoke-RestMethod -Uri 'https://ifconfig.me/ip' -TimeoutSec 5).Trim()
        Interfaces = Get-NetAdapter | Where-Object Status -eq 'Up' |
            Select-Object Name, Status, LinkSpeed, MacAddress
    }
}

#==============================================================================
# Unix-like helpers
#==============================================================================
# Path of a command, like `which` on Linux.
function which {
    param([Parameter(Mandatory)][string]$Command)
    Get-Command $Command -ErrorAction Stop | ForEach-Object {
        if ($_.Source) { $_.Source } else { "$($_.CommandType): $($_.Name)" }
    }
}
Set-Alias -Name whereis -Value which

function grep {
    param(
        [Parameter(Mandatory)][string]$Pattern,
        [string]$Path = '*',
        [switch]$CaseSensitive,
        [Alias('r')][switch]$Recurse
    )
    if ($Recurse) {
        Get-ChildItem -Path $Path -File -Recurse -ErrorAction SilentlyContinue |
            Select-String -Pattern $Pattern -CaseSensitive:$CaseSensitive
    } else {
        Select-String -Path $Path -Pattern $Pattern -CaseSensitive:$CaseSensitive
    }
}

function lsh { Get-ChildItem -Force @args }
Set-Alias -Name ll -Value Get-ChildItem

function pkill {
    param([Parameter(Mandatory)][string]$Name, [switch]$Force)
    Get-Process -Name $Name -ErrorAction Stop | Stop-Process -Force:$Force
}

function pgrep {
    param([Parameter(Mandatory)][string]$Name, [switch]$Detailed)
    $processes = Get-Process -Name $Name -ErrorAction Stop
    if ($Detailed) { $processes | Select-Object Id, Name, CPU, WorkingSet, Path }
    else { $processes | Select-Object Id, Name }
}

function head {
    param([Parameter(Mandatory)][string]$Path, [int]$Lines = 10)
    Get-Content -LiteralPath $Path -TotalCount $Lines
}

function tail {
    param([Parameter(Mandatory)][string]$Path, [int]$Lines = 10, [Alias('f')][switch]$Wait)
    Get-Content -LiteralPath $Path -Tail $Lines -Wait:$Wait
}

# Replace text in a file (regex), keeping UTF-8 without BOM in both editions.
function sed {
    param(
        [Parameter(Mandatory)][string]$File,
        [Parameter(Mandatory)][string]$Find,
        [Parameter(Mandatory)][string]$Replace
    )
    $fullPath = (Resolve-Path -LiteralPath $File).Path
    $text = [IO.File]::ReadAllText($fullPath)
    [IO.File]::WriteAllText($fullPath, ($text -replace $Find, $Replace), (New-Object Text.UTF8Encoding($false)))
}

# Set an environment variable for this session (value is not echoed).
function export {
    param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Value)
    [Environment]::SetEnvironmentVariable($Name, $Value, 'Process')
}

function unzip {
    param([Parameter(Mandatory)][string]$File, [string]$Destination = '.')
    Expand-Archive -LiteralPath $File -DestinationPath $Destination
}

function uptime {
    $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    $span = (Get-Date) - $boot
    [PSCustomObject]@{ Since = $boot; Days = $span.Days; Hours = $span.Hours; Minutes = $span.Minutes }
}

# Create a file, or update its timestamp if it exists.
function touch {
    param([Parameter(Mandatory)][string]$File)
    if (Test-Path -LiteralPath $File) { (Get-Item -LiteralPath $File).LastWriteTime = Get-Date }
    else { New-Item -ItemType File -Path $File | Out-Null }
}

function df {
    Get-Volume | Where-Object DriveLetter | Sort-Object DriveLetter | Select-Object DriveLetter, FileSystemLabel,
        @{ N = 'Size(GB)'; E = { [math]::Round($_.Size / 1GB, 2) } },
        @{ N = 'Free(GB)'; E = { [math]::Round($_.SizeRemaining / 1GB, 2) } },
        @{ N = 'Free(%)'; E = { if ($_.Size) { [math]::Round($_.SizeRemaining / $_.Size * 100, 1) } } }
}

# Windows 11 24H2+ has sudo.exe built in (enabled by setup.ps1). Only older
# systems get a fallback that opens an elevated window.
if (-not (Get-Command sudo.exe -ErrorAction SilentlyContinue)) {
    function sudo {
        $shell = (Get-Process -Id $PID).Path
        if ($args.Count -gt 0) {
            Start-Process $shell -Verb RunAs -ArgumentList @('-NoExit', '-Command', ($args -join ' '))
        } else {
            Start-Process $shell -Verb RunAs
        }
    }
}

# Editor: first one found. Not aliased to "edit": that is Microsoft Edit,
# built into Windows 11 since 25H2.
$EDITOR = foreach ($candidate in 'code', 'notepad++', 'vim', 'edit', 'notepad') {
    if (Test-CommandExists $candidate) { $candidate; break }
}
function Edit-Profile { & $EDITOR $ProfileLocal }
function Edit-DotfilesProfile { & $EDITOR $PSCommandPath }

#==============================================================================
# Local additions, update check, welcome
#==============================================================================
if (Test-Path -LiteralPath $ProfileLocal) {
    . $ProfileLocal
}

# One-shot calls (powershell -Command ..., also from sshd) end here: any output
# would break scp and sftp to this machine.
$startArgs = [Environment]::GetCommandLineArgs()
if (($startArgs -match '^[-/](c|command|f|file|e|ec|encodedcommand|noni\w*)$') -and -not ($startArgs -match '^[-/]noe\w*$')) {
    Remove-Variable startArgs, candidate -ErrorAction SilentlyContinue
    return
}

# Once per boot, look for a new signed release in the background
# (windows\update.ps1). Show the result of the last run here.
$noticeFile = Join-Path $DotfilesStateDir 'notice'
if (Test-Path -LiteralPath $noticeFile) {
    Get-Content -LiteralPath $noticeFile | ForEach-Object { Write-Host $_ -ForegroundColor Yellow }
    Remove-Item -LiteralPath $noticeFile -Force -ErrorAction SilentlyContinue
}
if ($DotfilesAutoUpdate) {
    # Cheap check without CIM: was last-boot written before this boot? Uptime
    # from the tick counter (32 bit in 5.1, wraps after 49 days; then
    # update.ps1 runs once more and compares the exact boot time itself).
    $bootFile = Join-Path $DotfilesStateDir 'last-boot'
    $uptimeMs = if ($PSVersionTable.PSVersion.Major -ge 7) { [Environment]::TickCount64 }
                else { [long][Environment]::TickCount -band 4294967295 }
    $bootedAt = (Get-Date).AddMilliseconds(-$uptimeMs)
    if (-not (Test-Path -LiteralPath $bootFile) -or (Get-Item -LiteralPath $bootFile).LastWriteTime -lt $bootedAt) {
        # A background job: no window (Start-Process -WindowStyle Hidden can
        # still open a tab when Windows Terminal is the default terminal).
        $updateScript = Join-Path $DotfilesDir 'windows\update.ps1'
        Start-Job -Name dotfiles-update -ScriptBlock { & $using:updateScript -Auto } | Out-Null
    }
}
Remove-Variable startArgs, noticeFile, bootFile, uptimeMs, bootedAt, updateScript, candidate -ErrorAction SilentlyContinue

if ($DotfilesWelcome -and $global:DotfilesIsAdmin) {
    Write-Host 'Running with administrator privileges' -ForegroundColor Red
}
