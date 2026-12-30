#Requires -Version 5.1
<#
.SYNOPSIS
    Checks the PowerShell scripts. Works in Windows PowerShell 5.1 and PowerShell 7.

.DESCRIPTION
    Syntax, plain ASCII and PSScriptAnalyzer, on every system with PowerShell. Needs the module
    PSScriptAnalyzer.

.PARAMETER Install
    Also tests windows\update.ps1 and windows\install.ps1 with a signing key and a repository made
    for the test, and loads the profile. This changes the profile and the Git configuration of the
    current user, so it is meant for the CI or a test VM. Needs git and GnuPG.
#>
param([switch]$Install)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$failures = 0
function Assert-That([string]$What, [bool]$Condition, [string]$Detail) {
    if ($Condition) { Write-Host "ok    $What"; return }
    Write-Host "FAIL  $What"
    if ($Detail) { Write-Host "      $Detail" }
    $script:failures++
}

$settings = Join-Path $root 'PSScriptAnalyzerSettings.psd1'
$scripts = Get-ChildItem -Path (Join-Path $root 'windows'), (Join-Path $root 'tools'), $PSScriptRoot -Filter *.ps1
foreach ($script in $scripts) {
    $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$null, [ref]$errors)
    $errors | ForEach-Object { Write-Host "$($script.Name):$($_.Extent.StartLineNumber) $($_.Message)" }
    Assert-That "$($script.Name): syntax" (-not $errors)
    # 5.1 reads files without BOM as ANSI.
    Assert-That "$($script.Name): only ASCII" ([IO.File]::ReadAllText($script.FullName) -notmatch '[^\x00-\x7F]')
    $findings = @(Invoke-ScriptAnalyzer -Path $script.FullName -Settings $settings)
    $findings | ForEach-Object { Write-Host "$($script.Name):$($_.Line) $($_.RuleName): $($_.Message)" }
    Assert-That "$($script.Name): PSScriptAnalyzer" ($findings.Count -eq 0)
}

# winget refuses portable packages in an elevated session, so setup.ps1 cannot install them.
$machinePackages = [IO.File]::ReadAllText((Join-Path $root 'windows/configuration.winget'))
$userSetup = [IO.File]::ReadAllText((Join-Path $root 'windows/user.ps1'))
foreach ($id in 'sharkdp.fd', 'dandavison.delta', 'ajeetdsouza.zoxide', 'BurntSushi.ripgrep.MSVC', 'sharkdp.bat', 'AGWA.git-crypt', 'albertony.npiperelay') {
    Assert-That "${id}: installed by user.ps1, not elevated" ($userSetup.Contains("'$id'") -and -not $machinePackages.Contains("id: $id"))
}

# The choice of the WSL distribution, with answers in place of the keyboard.
. (Join-Path $root 'windows/wsl.ps1')
$answers = New-Object Collections.Queue
function Read-Host { if ($answers.Count -eq 0) { throw 'asked without need' }; $answers.Dequeue() }
function Get-Choice([string[]]$Typed, [string]$Wanted, [string[]]$Installed) {
    $answers.Clear()
    $Typed | Where-Object { $null -ne $_ } | ForEach-Object { $answers.Enqueue($_) }
    Select-WslDistribution -Wanted $Wanted -Installed $Installed
}
Assert-That 'WSL: Return takes Ubuntu' ((Get-Choice @('')) -eq 'Ubuntu-26.04')
Assert-That 'WSL: 2 takes Arch Linux' ((Get-Choice @('2') -Installed 'docker-desktop') -eq 'archlinux')
Assert-That 'WSL: a wrong answer asks again' ((Get-Choice @('3', '1')) -eq 'Ubuntu-26.04')
Assert-That 'WSL: the parameter needs no question' ((Get-Choice -Wanted 'Debian') -eq 'Debian')
Assert-That 'WSL: an installed one needs no question' ((Get-Choice -Installed 'docker-desktop', 'archlinux') -eq 'archlinux')
Assert-That 'WSL: with both, the default stays' ((Get-Choice -Installed 'archlinux', 'Ubuntu-26.04') -eq '')
Assert-That 'WSL: Ubuntu goes on with its setup' ((Get-WslNextStep 'Ubuntu-26.04')[-1] -like '*/ubuntu.sh')
Assert-That 'WSL: Arch Linux goes on with its setup' (-not ((Get-WslNextStep 'archlinux') -match 'ubuntu') -and (Get-WslNextStep 'archlinux')[-1] -like '*/arch.sh')
Assert-That 'WSL: another one goes on with install.sh' ((Get-WslNextStep 'Debian')[-1] -like '*/install.sh --release')
Remove-Item Function:\Read-Host

# winget cannot update some packages of the user as administrator, so only the machine part is elevated.
$profileAst = [Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'windows/profile.ps1'), [ref]$null, [ref]$null)
$profileAst.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -like 'Update-*Software' }, $true) |
    ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
$calls = New-Object Collections.ArrayList
$elevated = $false
function Test-Admin { $elevated }
function Assert-Admin { if (-not $elevated) { throw 'not elevated' } }
function Test-CommandExists([string]$Command) { $Command -in 'winget', 'sudo.exe', 'Update-PSResource' }
function Get-Module { }
function Update-PSResource { [void]$calls.Add('modules') }
function winget { [void]$calls.Add("winget $args") }
function sudo.exe { [void]$calls.Add("sudo $($args[-1])") }
$sudoMode = 3
function Get-ItemProperty { [PSCustomObject]@{ Enabled = $sudoMode } }
function Start-Process { [void]$calls.Add("window $args") }
Update-AllSoftware *> $null
Assert-That 'Updates: a normal window elevates only the machine part' ($calls[0] -eq 'sudo Update-MachineSoftware' -and $calls.Count -eq 3)
Assert-That 'Updates: then the packages and modules of the user' ($calls[1] -like 'winget upgrade --all*' -and $calls[1] -notlike '*--scope*' -and $calls[2] -eq 'modules')
foreach ($sudoMode in 0, 1) {
    $calls.Clear()
    Update-AllSoftware *> $null
    Assert-That "Updates: with sudo in mode $sudoMode, the new window stays open" ($calls[0] -like 'window *-NoExit*Update-MachineSoftware*' -and $calls.Count -eq 3)
}
$calls.Clear()
$elevated = $true
Update-AllSoftware *> $null
Assert-That 'Updates: as administrator, only packages of the machine' ($calls.Count -eq 1 -and $calls[0] -like 'winget upgrade --all --scope machine*')
'Test-Admin', 'Assert-Admin', 'Test-CommandExists', 'Get-Module', 'Update-PSResource', 'winget', 'sudo.exe', 'Get-ItemProperty', 'Start-Process' |
    ForEach-Object { Remove-Item "Function:\$_" }

if ($Install) {
    # Git and gpg report progress on stderr, which 5.1 would turn into errors.
    $ErrorActionPreference = 'Continue'
    . (Join-Path $root 'windows\common.ps1')
    $gpg = Get-GpgPath
    if (-not $gpg) { throw 'The tests need GnuPG.' }

    $work = Join-Path ([IO.Path]::GetTempPath()) ('dotfiles-test-' + [Guid]::NewGuid())
    $source = Join-Path $work 'source'
    $clone = Join-Path $work 'clone'
    $savedGnupgHome = $env:GNUPGHOME
    $env:GNUPGHOME = Join-Path $work 'gnupg'
    New-Item -ItemType Directory -Path $env:GNUPGHOME, $source -Force | Out-Null

    function Get-NewKey([string]$Name) {
        $batch = Join-Path $work "$Name.txt"
        Set-Content -LiteralPath $batch -Encoding Ascii -Value @(
            '%no-protection', 'Key-Type: eddsa', 'Key-Curve: ed25519', 'Key-Usage: sign'
            "Name-Real: $Name", "Name-Email: $Name@example.invalid", '%commit')
        & $gpg --batch --quiet --generate-key $batch 2>&1 | Out-Null
        (& $gpg --list-keys --with-colons "$Name@example.invalid" 2>$null | Select-String '^fpr:+([0-9A-F]+):' |
            Select-Object -First 1).Matches[0].Groups[1].Value
    }
    function Invoke-TestGit { & git -C $source -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false -c "gpg.program=$($gpg -replace '\\', '/')" @args 2>&1 | Out-Null }
    function Test-Release([string]$Tag) {
        ((& git -C $clone describe --exact-match --tags HEAD 2>&1) -join '') -eq $Tag
    }
    # In a process of its own, as the script ends with exit.
    function Invoke-Update([string]$Mode) {
        $shell = (Get-Process -Id $PID).Path
        (& $shell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $clone 'windows\update.ps1') "-$Mode" 2>&1) -join ' '
    }

    try {
        $key = Get-NewKey good
        $foreign = Get-NewKey foreign
        foreach ($file in (& git -C $root ls-files --cached --others --exclude-standard)) {
            $target = Join-Path $source $file
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $root $file) -Destination $target
        }
        # The foreign key comes along but is not allowed, so that only the list can refuse it.
        & $gpg --armor --yes --output (Join-Path $source 'keys\dotfiles-signing-key.asc') --export $key $foreign
        Set-Content -LiteralPath (Join-Path $source 'keys\allowed-fingerprints') -Value $key -Encoding Ascii
        Invoke-TestGit init --quiet
        Invoke-TestGit add --all
        Invoke-TestGit commit --quiet -m first
        Invoke-TestGit -c tag.gpgsign=false tag -a -m v0.1.0 v0.1.0
        & git clone --quiet $source $clone 2>&1 | Out-Null

        $output = Invoke-Update First
        Assert-That 'an unsigned release is refused' (($output -match 'invalid or missing') -and -not (& git -C $clone status | Select-String 'detached')) $output
        Invoke-TestGit tag --force -s -u $key -m v0.1.0 v0.1.0
        $output = Invoke-Update First
        Assert-That 'a signed release is installed' (($output -match 'Updated:') -and (Test-Release v0.1.0)) $output

        Invoke-TestGit commit --quiet --allow-empty -m second
        Invoke-TestGit tag -s -u $foreign -m v0.2.0 v0.2.0
        $output = Invoke-Update Now
        Assert-That 'a release signed by another key is refused' (($output -match 'unknown key') -and (Test-Release v0.1.0)) $output
        Invoke-TestGit tag --force -s -u $key -m v0.2.0 v0.2.0
        $output = Invoke-Update Now
        Assert-That 'a new signed release is installed' (($output -match 'Updated:') -and (Test-Release v0.2.0)) $output

        $profileFile = (Resolve-Path (Join-Path $clone 'windows\profile.ps1')).Path
        foreach ($shell in 'powershell', 'pwsh') {
            $command = '(Get-Command Edit-DotfilesProfile).ScriptBlock.File'
            $output = @(& $shell -NoLogo -NonInteractive -ExecutionPolicy Bypass -Command $command 2>&1) -join '|'
            # Anything more than the result would break scp and sftp to this machine.
            Assert-That "${shell}: the profile loads and prints nothing else (got: $output)" ($output -eq $profileFile)
        }
    } finally {
        & (Join-Path (Split-Path $gpg) 'gpgconf.exe') --kill all 2>&1 | Out-Null
        $env:GNUPGHOME = $savedGnupgHome
        Write-Host "The profile now loads $clone; run windows\install.ps1 to change that."
    }
}

if ($failures -gt 0) { Write-Host "$failures of the checks failed."; exit 1 }
Write-Host 'All checks passed.'
