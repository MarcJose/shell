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

Removes preinstalled apps and the inbox OpenSSH client, installs the winget packages (including a current OpenSSH) and npiperelay, deletes the shortcuts on the public desktop, prefers post-quantum TLS, turns off web results in the Start menu search, enables long paths and WSL and deploys the PowerShell profile. Restart Windows afterwards.

```powershell
Set-ExecutionPolicy Unrestricted -Force;
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/install.ps1) } -CreateSymLink -Force -CreateLocalProfile";
```

Switches to leave out steps: `-SkipBloatwareRemoval`, `-SkipPackageManagers`, `-SkipPackages`, `-SkipWSL`.

#### 2. As User (after the restart)

Installs PowerShell 7 for the user (MSIX), adds post-quantum `KexAlgorithms` to `~/.ssh/config`, applies the Windows preferences, writes `~/.wslconfig` and installs Ubuntu in WSL as the default distribution.

Windows preferences:

- Dark mode, automatic accent color on Start, taskbar and title bars
- Taskbar: Start button on the left, no search box, task view, chat or Copilot button, only on the main display, all pins removed (first run only), clock in the notification center
- Desktop: only the Recycle Bin, shortcuts deleted (first run only)
- Start: more pins, no most used or recently added apps, no recommendations
- Search: no Bing, no cloud content, no search history
- Lock screen without Windows Spotlight and widgets
- No silent reinstall of removed apps, no tips, suggestions or advertising ID
- Explorer: file extensions and hidden files shown, opens "This PC", no frequent folders, recommendations or cloud files on Home, copy dialog with details, delete confirmation, classic context menu
- Clipboard history, text suggestions for the hardware keyboard, no game mode or Game Bar on the Xbox button, Windows Terminal as default terminal

Explorer restarts at the end.

```powershell
Set-ExecutionPolicy -Scope CurrentUser Bypass -Force;
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/user.ps1) }";
```

Switches to leave out steps: `-SkipPreferences`, `-SkipWSL`.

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

### Testing the Windows setup

`tools/new-windows-test-vm.ps1` creates a Hyper-V VM (Windows 11, nested virtualization for WSL) to try the scripts on a fresh Windows. Run it in an elevated PowerShell on the host:

```powershell
.\tools\new-windows-test-vm.ps1 -IsoPath C:\path\to\Win11.iso
```

Press a key at "Press any key to boot from CD or DVD", install Windows, then take a checkpoint (`Checkpoint-VM -Name shell-test-win11 -SnapshotName fresh`) to go back to before each test run.

## Updates

Configurations automatically update on shell startup after system reboot by pulling the latest version from this repository.

## License

MIT
