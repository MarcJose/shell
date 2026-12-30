# Usage

- [Linux and WSL](#linux-and-wsl)
- [Arch Linux in WSL](#arch-linux-in-wsl)
- [A whole Arch machine](#a-whole-arch-machine)
- [A whole Ubuntu machine](#a-whole-ubuntu-machine)
- [Windows 11](#windows-11)
- [Local settings](#local-settings)
- [Updates](#updates)
- [Old installations](#old-installations)

## Linux and WSL

You need Git to clone the repository, GnuPG to check the signatures of the releases, and zsh.
`install.sh` installs no programs:

```sh
sudo apt install git gnupg zsh               # Ubuntu
sudo pacman -S --needed git gnupg zsh        # Arch Linux
```

```sh
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/install.sh --release
```

`install.sh` links `~/.profile`, `~/.zshenv` and `~/.zshrc` into the clone, and creates the
directories that the configuration expects. Existing files go to
`~/.local/state/dotfiles/backup/<date>/`. Running it again changes nothing.

With `--release`, it also switches the clone to the newest signed release, and prints the
fingerprint of the signing key first. Without it, the clone stays on its branch and gets no
automatic updates.

These are used if they are installed: `fzf`, `fd`, `bat`, `zoxide`,
`zsh-autosuggestions`, `zsh-syntax-highlighting`, `zsh-history-substring-search`, `trash-cli`,
`cowsay`, `pkgfile` on Arch and `command-not-found` on Ubuntu.

In WSL, the aliases for packages, such as `update` and `finstall`, fit the distribution: `pacman` on
Arch, `apt` on Ubuntu.

In WSL, `ssh`, `scp` and `sftp` are the programs of Linux if a socket in `SSH_AUTH_SOCK` leads to the
SSH agent of Windows, through `wsl2-ssh-agent` or `socat` with `npiperelay`. Without one, they are
aliases for the programs of Windows. Those of Linux read `~/.ssh/config` of WSL. To use the hosts of
Windows as well, put `Include /mnt/c/Users/<name>/.ssh/config` in its first line. Git always uses
`ssh.exe`.

The `~/.ssh/config` from the setup of Ubuntu or Arch has `IdentitiesOnly yes`, so `ssh` offers only the keys
whose file it finds in WSL. For a key in the agent of Windows, copy the public key (`.pub`) to
`~/.ssh` of WSL and name it in an `IdentityFile`; the private key stays in Windows.

On Arch, `update` and `upgrade` also use `yay`, `plocate`, `pkgfile`, `reflector` and `pacman-contrib`, and
skip those that are not installed.

## Arch Linux in WSL

`windows\user.ps1` offers to install Arch, see [Windows 11](#windows-11). Otherwise, install the
official image from PowerShell. It needs WSL 2:

```powershell
wsl --install archlinux
```

The image has only the basic packages, without `sudo`, and starts as root. The shell files belong to a
normal user, so create one first. Run this in Arch as root, with your name in the first line:

```sh
name=me
pacman -Syu --needed sudo git gnupg zsh
useradd -m -G wheel -s /usr/bin/zsh "$name"
passwd "$name"
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/wheel
chmod 0440 /etc/sudoers.d/wheel
printf '\n[user]\ndefault=%s\n' "$name" >> /etc/wsl.conf
```

Restart Arch from PowerShell, so that it starts as this user:

```powershell
wsl --terminate archlinux
wsl -d archlinux
```

zsh offers to create a configuration on the first start: answer with `q`. Then go on with
[A whole Arch machine](#a-whole-arch-machine), or for the shell files only, with
[Linux and WSL](#linux-and-wsl).

## A whole Arch machine

`linux/setup/arch.sh` is the counterpart of the [setup of Ubuntu](#a-whole-ubuntu-machine), with the same
options. Run it as your normal user:

```sh
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/setup/arch.sh
```

It installs the same as on Ubuntu, with these differences:

- The packages come from Arch, under their names there. The JDK is the newest one, not the one with
  long-term support.
- Nearly everything comes from the package sources or, through `yay`, from the AUR, so that `update` keeps
  it up to date. Anybody can upload to the AUR, and nobody checks it. To leave it out, use
  `--skip aur,ibm-odbc,security,ai,pentest,apps`. Only Semgrep comes from `pipx`, because its
  package in the AUR does not start; run the module `security` again to update it.
- Burp Suite, DirBuster, Chromium, Ollama and `arch-audit` are only on Arch.
- Ollama and PostgreSQL stay off. PostgreSQL needs a data directory before its first start:
  `sudo -u postgres initdb -D /var/lib/postgres/data`.
- The SSH server is hardened, but stays off. Turn it on with `sudo systemctl enable --now sshd`.
- `libpam-tmpdir` is missing.

All distributions in WSL share one network. If Ubuntu and Arch run at the same time, only one of
them gets the ports of nginx and MariaDB, and two Docker services can get in each other's way.

## A whole Ubuntu machine

`linux/setup/ubuntu.sh` turns a fresh Ubuntu 26.04, native or in WSL, into a development machine. It
also links the shell files. Run it as your normal user; it calls `sudo` where needed. You need
only Git beforehand, the setup installs the rest:

```sh
sudo apt install git
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/setup/ubuntu.sh
```

| Option | What it does |
|---|---|
| `--list` | shows the modules |
| `--only web,user` | runs only these modules |
| `--skip web,docker` | leaves out these modules |
| `--yes` | takes the defaults instead of asking |

The modules set up:

- packages, and the package sources of Docker, HashiCorp, Trivy and Kubernetes
- hardening of the system and of the SSH server
- the settings of WSL
- Docker
- a web stack of nginx, PHP-FPM, MariaDB and phpMyAdmin, for localhost only
- the IBM i Access ODBC driver
- the user environment: SSH, Git, GnuPG and editors
- Rust, and Node.js through nvm
- Gitleaks, TruffleHog and Semgrep, which find secrets and weak spots in code, and Safe Chain, which keeps
  malicious npm and pip packages away
- Claude Code and the GitHub Copilot CLI
- tools for Kubernetes, clouds and containers, and checks for code and workflows
- `pentest`: Metasploit, ZAP, sqlmap, Nikto, Nuclei and ffuf, only for systems that you may test
- `apps`: Firefox and Google Chrome

The last two are large; `--skip pentest,apps` leaves them out.

Every module can run again without changing anything. Packages that the release does not have are
reported and skipped, and so is what a vendor does not deliver; run the setup again later for these. Downloads outside of apt are checked: the AWS CLI by its signature, TFLint
and Helm by the checksum of the release, the programs from GitHub by the one that GitHub names, and the unsigned IBM package by the checksum in its index. The
Session Manager plugin of AWS has none of these, and is only downloaded over HTTPS.

At the end, a fresh clone switches to the newest signed release, so that it updates itself. The setup asks
first. A clone on another branch, with changes or with commits of its own stays as it is.

A new `~/.ssh/config` allows only post-quantum key exchange, with exceptions for Azure DevOps and AWS. Put
hosts of your own into `~/.ssh/config.local`. A server that is too old for it, with the message
`no matching key exchange method found`, needs its own `KexAlgorithms` there.

`ssh` adds a key to the agent when it is first used, on Linux for 8 hours. The agent of Windows, which WSL
uses as well, knows no time limit and keeps keys even after a restart. Remove them with `ssh-add -D`.

Only the user who runs the setup may log in to the SSH server, with a key and then the password. To limit
the networks as well, set `SSH_ALLOW_FROM`, for example
`SSH_ALLOW_FROM=192.168.0.0/16,127.0.0.1 linux/setup/ubuntu.sh --only ssh`. Without it, a later run removes
the limit. `SSH_PORT` changes the port in the same way.

The setup leaves existing personal files alone, such as `~/.ssh/config` and those of Git, GnuPG, vim,
AWS and npm. On machines from the old `wsl-ubuntu/setup.sh`, it unlocks `/etc/resolv.conf`, and
replaces the old package sources, their keys, the link of the Docker socket and the sudoers file
with `Defaults insults`.

### WSL

The setups also install `wsl-open`, `wsl2-ssh-agent` and `wsl-hello-sudo`, which confirms `sudo` with Windows
Hello. The last one is only in `/opt/wsl-hello-sudo`; run its `install.sh` to turn it on.

`windows\user.ps1` writes these settings. Without it, put them into `%UserProfile%\.wslconfig` on
Windows:

```ini
[wsl2]
networkingMode=mirrored
dnsTunneling=true
autoProxy=true

[experimental]
autoMemoryReclaim=gradual
sparseVhd=true
```

## Windows 11

### Only the profile

You need Git and GnuPG, see the [README](../README.md#install). `windows\install.ps1 -Release` needs no
admin rights. It writes a loader of two lines into the
profiles of PowerShell 7 and Windows PowerShell 5.1, which loads `windows\profile.ps1` from the
clone. Existing profiles go to `%LOCALAPPDATA%\dotfiles\backup\`. It also adds the shared Git
settings to your global configuration through `include.path`.

### A whole Windows machine

You need only Git beforehand, which the first step installs. GnuPG and the rest come with the setup.

1. In a **normal** PowerShell window, so that the clone belongs to your user. Git refuses clones
   from an elevated window with "dubious ownership":

   ```powershell
   winget install --id Git.Git --exact --source winget
   $env:Path += ";$env:ProgramFiles\Git\cmd"
   git clone https://github.com/MarcJose/shell.git "$HOME\.dotfiles"
   ```

2. In an **elevated** Windows PowerShell with the same user account. Restart Windows afterwards:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   & "$HOME\.dotfiles\windows\setup.ps1"
   ```

3. After the restart, in a **normal** window again:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   & "$HOME\.dotfiles\windows\user.ps1"
   ```

Then run `linux/setup/ubuntu.sh` inside of Ubuntu, or follow [Arch Linux in WSL](#arch-linux-in-wsl).
`user.ps1 -Distribution archlinux` chooses without a question. Both scripts can run again, and
`-Skip debloat,wsl` leaves steps out. A failing step is reported at the end.

The steps of `setup.ps1`, for the machine:

| Step | What it does |
|---|---|
| `debloat` | removes preinstalled apps, among them Xbox, Outlook, Media Player and Widgets; keeps Snipping Tool, Teams, OneDrive and Photos |
| `openssh` | removes the OpenSSH client of Windows, which the package from winget replaces |
| `packages` | installs the apps and tools in [`configuration.winget`](../windows/configuration.winget) |
| `sudo` | turns on the `sudo` of Windows 11 24H2 and newer |
| `sshagent` | starts the OpenSSH agent automatically, also for WSL; turns off the SSH server of the package, which would block port 22 in WSL |
| `system` | prefers post-quantum TLS, turns on long paths, turns off web results in Start, deletes the shortcuts on the public desktop |
| `wsl` | turns on WSL |

The steps of `user.ps1`, for your user:

| Step | What it does |
|---|---|
| `packages` | installs PowerShell 7, `fd`, `delta`, `zoxide`, `ripgrep`, `bat`, `git-crypt` and `npiperelay` |
| `modules` | installs `PSWindowsUpdate` and `PSFzf` for both versions of PowerShell |
| `vscode` | installs extensions of VS Code |
| `sshconfig` | creates `~/.ssh/config` with post-quantum key exchange, or adds only `KexAlgorithms` to an existing one; your own hosts go into `~/.ssh/config.local` |
| `preferences` | changes the settings below and restarts Explorer |
| `profile` | runs `windows\install.ps1 -Release` |
| `wsl` | writes `.wslconfig`, asks whether you want Ubuntu 26.04 or Arch Linux, and installs it as the default distribution |

The execution policy of your user becomes `RemoteSigned`.

The step `preferences` sets:

- **Colors.** Dark mode, and an automatic accent color on Start, the taskbar and title bars.
- **Taskbar.** Start on the left, only on the main display, without search box, task view, chat and
  Copilot. The first run removes all pins. The clock is in the notification center.
- **Desktop.** Only the Recycle Bin. The first run deletes the shortcuts.
- **Start.** More pins, without recent apps, most used apps and recommendations.
- **Search.** Without Bing, cloud content and search history.
- **Lock screen.** Without Windows Spotlight and widgets.
- **Advertising.** No silent installation of apps, no tips and suggestions, no advertising ID.
- **Explorer.** Shows file extensions and hidden files, opens "This PC", asks before deleting, and has
  the classic context menu. Home has no frequent folders, recommendations or cloud files.
- **Other.** Clipboard history, text suggestions for the hardware keyboard, no game mode, no Game Bar on
  the Xbox button, and Windows Terminal as the default terminal.

The setup no longer uses Scoop and Chocolatey. Uninstall them if you need them for nothing else.

## Local settings

What belongs to one machine goes into files that are never overwritten:

| System | Files |
|---|---|
| Linux | `~/.profile.local`, `~/.zshenv.local`, `~/.zshrc.local` |
| Windows | `Microsoft.PowerShell_profile.local.ps1` beside `$PROFILE` |

Every new terminal reads `~/.profile.local` and `~/.zshrc.local`, so aliases work in both. Other
programs of the desktop get the variables of `~/.profile.local` with the next login.

Two settings go there as well:

| Linux, in `~/.zshrc.local` | Windows | What it turns off |
|---|---|---|
| `DOTFILES_WELCOME=0` | `$DotfilesWelcome = $false` | the welcome message |
| `DOTFILES_AUTO_UPDATE=0` | `$DotfilesAutoUpdate = $false` | the automatic updates |

## Updates

These are the updates of shell itself. For all other programs, there is `update` on Linux, and `Update-AllSoftware`
in PowerShell. Start that one in a normal window: it asks for admin rights only for Windows and the packages of the
machine, because winget cannot update some packages of your user as administrator. Unless `sudo` of
Windows works in the same window, that part gets a window of its own, which stays open until you close it. On Arch, `update` also builds
packages from the AUR that end in `-git` again if their project has changed. Those that you installed
without `yay` count only after `yay -Y --gendb`, which is needed once.

Once per boot, the first interactive shell looks for a new signed release in the background, and the
next shell shows the result. [architecture.md](architecture.md#how-an-update-decides) has the rules.

A terminal that was open during the update keeps the old version, also the first one after the boot. On
Linux, it says so at its next prompt: `exec zsh` loads the new version there. New terminals need nothing.

| | Linux | Windows |
|---|---|---|
| Update by hand | `linux/update.sh --now` | `windows\update.ps1 -Now` |
| Log | `~/.local/state/dotfiles/update.log` | `%LOCALAPPDATA%\dotfiles\update.log` |

Windows needs GnuPG for the signature, which `configuration.winget` installs.

## Old installations

Earlier versions copied their files into the home folder and updated themselves from `main`. They
switch on their own: the old updater fetches the new version, and the next terminal clones the
repository, changes to the newest signed release and links the new files. If something is missing, such
as the network, the shell starts with the old environment and the next one tries again.

Your local files and the history stay in use. Replaced files go to the backup folder.

Two cases need a step by hand:

- On Linux, the old updater clones over SSH. Without an SSH key at GitHub it never ran; install the
  new version once, as described above.
- On Windows, the switch needs Git, GnuPG and a normal window, not an elevated one.
