# Cross-Platform Dotfiles

Streamlined configuration files for zsh, bash, and PowerShell across Linux distributions and Windows.

## Supported Environments

- Arch Linux
- Ubuntu 26.04 LTS
- WSL Ubuntu 26.04 LTS
- Windows 11 (PowerShell)

## Features

- One shared zsh configuration for Arch, Ubuntu and WSL, with small per-OS overlays
- Dotfiles are symlinks into a local clone, so `git` shows every change
- Automatic updates, but only to GPG-signed release tags
- XDG Base Directory layout for as many tools as possible

## Installation

### Linux/WSL (zsh)

```shell
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/install.sh --release
```

`install.sh` links `~/.profile`, `~/.zshenv` and `~/.zshrc` into the clone,
moves existing files to `~/.local/state/dotfiles/backup/<date>/` and creates
the directories the configuration expects. Running it again changes nothing.

With `--release` it also switches the clone to the newest signed release. It
prints the fingerprint of the signing key first: compare it with the one
below before you trust the clone.

```text
2087 2A65 CEE6 033D CCD6  CA3A 32CA 43F6 C747 6822
```

Requirements: `zsh`, `git`, `gpg`. Optional, used when installed: `fzf`,
`fd`/`fd-find`, `bat`, `zoxide`, `zsh-autosuggestions`,
`zsh-syntax-highlighting`, `zsh-history-substring-search`, `trash-cli`,
`cowsay`, `pkgfile` (Arch) or `command-not-found` (Ubuntu).

#### Layout

| Path | Purpose |
|---|---|
| `linux/profile` | `~/.profile`: environment only (POSIX sh, no network, no aliases) |
| `linux/zshenv` | `~/.zshenv`: loads `~/.profile` for zsh, disables Ubuntu's global compinit |
| `linux/zshrc` | `~/.zshrc`: options, completion, plugins, key bindings, prompt |
| `linux/shell/*.sh` | shared functions and aliases (fzf, git, AWS/Terraform, system) |
| `linux/os/{arch,ubuntu,wsl}.sh` | package manager aliases and WSL specifics |
| `linux/install.sh`, `linux/update.sh` | setup and signed updates |
| `keys/` | public signing key and allowed fingerprints |

Machine-specific settings go into `~/.profile.local`, `~/.zshenv.local` or
`~/.zshrc.local`; they are never overwritten. In `~/.zshrc.local`,
`DOTFILES_WELCOME=0` hides the system info on start and
`DOTFILES_AUTO_UPDATE=0` turns the automatic update off.

#### Migrating from the old copies

Earlier versions were downloaded with `wget` from `archlinux/`, `ubuntu/` and
`wsl-ubuntu/` and updated themselves from `main`. Those directories are gone;
the old updater simply stops finding files. Install once as shown above, then
move anything personal from the backup into the `*.local` files.

### Ubuntu 26.04 / WSL: full machine setup

`linux/setup/ubuntu.sh` turns a fresh Ubuntu 26.04 (native or WSL) into the
development machine: packages and vendor repositories (Docker, HashiCorp,
OpenTofu, Trivy, Kubernetes), system and SSH hardening, WSL settings, Docker,
the web stack (nginx, PHP-FPM, MariaDB, phpMyAdmin, bound to localhost only),
the IBM i Access ODBC driver, the user environment and toolchains (Rust, Node
via nvm, Deno, Bun). It also links the dotfiles.

```shell
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/setup/ubuntu.sh
```

Run it as your normal user (it uses `sudo`). Every module can run again
without changing anything; `--list` shows them, `--only web,user` or
`--skip texlive` select them, `--yes` takes the defaults instead of asking.
Package names that do not exist in the release are reported and skipped.
Downloads outside apt are checked: the AWS CLI by its GPG signature, TFLint,
Deno and Bun by the checksums of their releases, the unsigned IBM package by
the SHA256 from its index.

Machines set up with the old `wsl-ubuntu/setup.sh` are repaired on the way:
the locked `/etc/resolv.conf` is unlocked so WSL can manage DNS again, old
`.list` sources and keys are replaced, the Docker socket symlink and the
`Defaults insults` sudoers file (unsupported by sudo-rs) are removed. Existing
personal configs (`~/.ssh/config`, git, GnuPG, vim, AWS, npm) are left alone.

For WSL, put this into `%UserProfile%\.wslconfig` on Windows:

```ini
[wsl2]
networkingMode=mirrored
dnsTunneling=true
autoProxy=true

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
```

### Windows (PowerShell)

#### As Administrator

```powershell
Set-ExecutionPolicy Unrestricted -Force
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/install.ps1) } -CreateSymLink -Force -CreateLocalProfile"
```

#### As User

This script activates the [WSL](https://learn.microsoft.com/de-de/windows/wsl/about). So you will have to activate the "Windows Virtual Machine Platform" and "Windows Subsystem for Linux" features in the Windows settings.

You can do this by either using the Windows GUI or by running the following command in an elevated PowerShell session:

```powershell
# Enabling Windows Subsystem for Linux
dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart

# Enabling Virtual Machine Platform.
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
```

Then you should restart so Windows can activate the required features before continuing with the installation script:

```powershell
Set-ExecutionPolicy -Scope CurrentUser Bypass -Force
iex "& { $(irm https://raw.githubusercontent.com/MarcJose/shell/main/windows/custom.ps1) } -Force"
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

### Linux/WSL

Once per boot, the first interactive shell starts `linux/update.sh --auto` in
the background. It fetches the release tags (`v*`) and switches to the newest
one only if

- the clone is a release checkout (detached on a `v*` tag, no local changes),
  so a development clone on a branch is never touched,
- the new tag builds on the installed one (no rollbacks to other histories),
- the tag is signed by a key listed in `keys/allowed-fingerprints`.

The key and the list are read from the installed, already verified release,
never from what was just downloaded. A new key therefore becomes valid only
through a release that is still signed with an old one. The result is shown
in the next shell; the log is in `~/.local/state/dotfiles/update.log`.
`linux/update.sh --now` runs the same check by hand.

### Publishing a release

```shell
git tag -s v1.0.0 -m "v1.0.0"
git push origin v1.0.0
```

### Windows

The PowerShell profile still updates itself from `main` on the first start
after a reboot. Moving it to signed releases as well is planned.

## License

MIT
