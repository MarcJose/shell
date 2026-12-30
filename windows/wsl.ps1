# The choice of the WSL distribution for user.ps1. Only functions, without Windows, so that
# tests/windows.ps1 can try them on every system.

$WslUbuntu = 'Ubuntu-26.04'
$WslArch = 'archlinux'

# Asks which distribution to install. Return alone takes Ubuntu.
function Read-WslDistribution {
    Write-Host '  Which Linux do you want in WSL?'
    Write-Host '    1) Ubuntu 26.04, with the setup of a whole development machine (default)'
    Write-Host '    2) Arch Linux, with the same setup'
    while ($true) {
        $answer = "$(Read-Host '  1 or 2')".Trim()
        switch -Regex ($answer) {
            '^(1|ubuntu.*)?$' { return $WslUbuntu }
            '^(2|arch.*)$' { return $WslArch }
        }
        Write-Host '  Please answer 1 or 2.'
    }
}

# The distribution to set up: the parameter, else one that is already there, else the answer.
# Empty if both are there: then the user has chosen the default already.
function Select-WslDistribution([string]$Wanted, [string[]]$Installed) {
    if ($Wanted) { return $Wanted }
    $present = @($Installed | Where-Object { $_ -eq $WslUbuntu -or $_ -eq $WslArch })
    if ($present.Count -eq 1) { return $present[0] }
    if ($present.Count -gt 1) { return '' }
    return Read-WslDistribution
}

# What to do inside of the distribution afterwards.
function Get-WslNextStep([string]$Distribution) {
    $clone = 'git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles'
    if ($Distribution -like 'Ubuntu*') {
        return @($clone, '~/.local/share/dotfiles/linux/setup/ubuntu.sh')
    }
    $steps = @()
    if ($Distribution -eq $WslArch) {
        $steps += '# As root, create your user first:'
        $steps += '# https://github.com/MarcJose/shell/blob/main/docs/usage.md#arch-linux-in-wsl'
    }
    if ($Distribution -eq $WslArch) { return $steps + @($clone, '~/.local/share/dotfiles/linux/setup/arch.sh') }
    return $steps + @($clone, '~/.local/share/dotfiles/linux/install.sh --release')
}
