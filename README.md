# Cross-Platform Dotfiles

Streamlined configuration files for zsh, bash, and PowerShell across Linux distributions and Windows.

## Supported Environments

- Arch Linux
- Ubuntu 24.04 LTS
- WSL Ubuntu 24.04 LTS
- Windows 11 (PowerShell)

## Features

- Consistent shell experience across platforms
- Platform-specific optimizations
- Automatic updates on shell startup
- Single source of truth for all configurations

## Installation

### Linux/WSL (ZSH)

#### Archlinux

```shell
wget -O ~/.profile "https://raw.githubusercontent.com/MarcJose/shell/main/archlinux/.profile"
wget -O ~/.zshrc   "https://raw.githubusercontent.com/MarcJose/shell/main/archlinux/.zshrc"
```

#### Ubuntu 24.04 LTS

```shell
wget -O ~/.profile "https://raw.githubusercontent.com/MarcJose/shell/main/ubuntu/.profile"
wget -O ~/.zshrc   "https://raw.githubusercontent.com/MarcJose/shell/main/ubuntu/.zshrc"
```

#### Ubuntu 24.04 LTS (WSL)

```shell
wget -O ~/.profile "https://raw.githubusercontent.com/MarcJose/shell/main/wsl-ubuntu/.profile"
wget -O ~/.zshrc   "https://raw.githubusercontent.com/MarcJose/shell/main/wsl-ubuntu/.zshrc"
```

### Windows (PowerShell)

#### 1. As Administrator

Removes preinstalled apps and the inbox OpenSSH client, installs the winget packages (including a current OpenSSH) and npiperelay, prefers post-quantum TLS, enables WSL and deploys the PowerShell profile. Restart Windows afterwards.

```powershell
Set-ExecutionPolicy Unrestricted -Force;
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072;
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/install.ps1) } -CreateSymLink -Force -CreateLocalProfile";
```

Switches to leave out steps: `-SkipBloatwareRemoval`, `-SkipPackageManagers`, `-SkipPackages`, `-SkipWSL`.

#### 2. As User (after the restart)

Adds post-quantum `KexAlgorithms` to `~/.ssh/config`, writes `~/.wslconfig` and installs Ubuntu in WSL.

```powershell
Set-ExecutionPolicy -Scope CurrentUser Bypass -Force;
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/user.ps1) }";
```

If you want to enable certain services in WSL on boot you can execute this as administrator:

```powershell
# Cron
$Action = New-ScheduledTaskAction -Execute "C:\Windows\System32\wsl.exe" -Argument "sudo /usr/sbin/service cron start"
$Trigger = New-ScheduledTaskTrigger -AtStartup
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$Task = New-ScheduledTask -Action $Action -Trigger $Trigger -Settings $Settings
Register-ScheduledTask -TaskName "WSL Cron Service Startup" -InputObject $Task -User "SYSTEM"

# Docker
$Action = New-ScheduledTaskAction -Execute "C:\Windows\System32\wsl.exe" -Argument "sudo /usr/sbin/service docker start"
$Trigger = New-ScheduledTaskTrigger -AtStartup
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$Task = New-ScheduledTask -Action $Action -Trigger $Trigger -Settings $Settings
Register-ScheduledTask -TaskName "WSL Docker Service Startup" -InputObject $Task -User "SYSTEM"
```

## Updates

Configurations automatically update on shell startup after system reboot by pulling the latest version from this repository.

## License

MIT
