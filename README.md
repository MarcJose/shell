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
`wsl-ubuntu/` and updated themselves from `main` once per boot. They switch on
their own: the old updater fetches `<os>/.zshrc`, now a link to
[`linux/migrate.zsh`](linux/migrate.zsh). The next terminal clones the
repository to `~/.local/share/dotfiles`, changes to the newest signed release
and links the new files. If that fails (offline, no release yet), the shell
starts with the old `~/.profile` and the next one tries again.

`~/.zshrc.local`, `~/.profile.local` and the history stay in use, replaced
files go to `~/.local/state/dotfiles/backup/<date>/`. The old updater clones
over SSH: without a GitHub SSH key it never ran, install once as shown above.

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

### Windows 11 (PowerShell)

1. In a **normal** PowerShell window (not elevated, so the clone belongs to
   your user; Git refuses clones owned by the Administrators group with
   "dubious ownership"):

   ```powershell
   winget install --id Git.Git --exact --source winget
   $env:Path += ";$env:ProgramFiles\Git\cmd"
   git clone https://github.com/MarcJose/shell.git "$HOME\.dotfiles"
   ```

2. In an **elevated** Windows PowerShell (Run as administrator) with the same
   user account, then restart Windows:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   & "$HOME\.dotfiles\windows\setup.ps1"
   ```

3. After the restart, in a **normal** PowerShell window again:

   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
   & "$HOME\.dotfiles\windows\user.ps1"
   ```

Both scripts can run again; `-Skip debloat,wsl` leaves steps out. A failing
step is reported at the end and does not stop the others.

`windows\setup.ps1` (machine-wide, elevated):

| Step | What it does |
|---|---|
| `debloat` | removes preinstalled apps, including Xbox, Outlook, Media Player and Widgets (keeps Snipping Tool, Teams, OneDrive, Photos) |
| `openssh` | removes the OpenSSH client that ships with Windows; the winget package replaces it |
| `packages` | `winget configure` with [`windows/configuration.winget`](windows/configuration.winget): the other apps and CLI tools |
| `sudo` | enables the built-in `sudo` (Windows 11 24H2+), inline mode |
| `sshagent` | starts the OpenSSH agent automatically; WSL uses it through npiperelay. Disables the SSH server that comes with the package, it would block port 22 in WSL |
| `system` | prefers post-quantum TLS, enables long paths, turns off web results in Start, deletes the shortcuts on the public desktop |
| `wsl` | enables WSL |

`windows\user.ps1` (for your user, not elevated):

| Step | What it does |
|---|---|
| `packages` | PowerShell 7, `fd` and `delta`, which winget installs per user |
| `modules` | `PSWindowsUpdate` and `PSFzf` for PowerShell 7 and 5.1 |
| `vscode` | VS Code extensions |
| `sshconfig` | adds post-quantum `KexAlgorithms` to `~/.ssh/config` |
| `preferences` | Windows settings, see below; restarts Explorer |
| `profile` | `windows\install.ps1 -Release`: profile loader, Git include, switch to the newest signed release |
| `wsl` | `%UserProfile%\.wslconfig` (mirrored networking, DNS tunneling) and `Ubuntu-26.04` as the default distribution; asks for your Linux user |

The execution policy for your user becomes `RemoteSigned`. Afterwards run
`linux/setup/ubuntu.sh` inside Ubuntu (see above).

The `preferences` step sets:

- Dark mode, automatic accent color on Start, taskbar and title bars
- Taskbar: Start button on the left, no search box, task view, chat or Copilot button, only on the main display, all pins removed (first run only), clock in the notification center
- Desktop: only the Recycle Bin, shortcuts deleted (first run only)
- Start: more pins, no most used or recently added apps, no recommendations
- Search: no Bing, no cloud content, no search history
- Lock screen without Windows Spotlight and widgets
- No silent reinstall of removed apps, no tips, suggestions or advertising ID
- Explorer: file extensions and hidden files shown, opens "This PC", no frequent folders, recommendations or cloud files on Home, copy dialog with details, delete confirmation, classic context menu
- Clipboard history, text suggestions for the hardware keyboard, no game mode or Game Bar on the Xbox button, Windows Terminal as default terminal

`windows\install.ps1` alone (no admin needed) links only the profile: it
writes a two-line loader into the profiles of PowerShell 7 and Windows
PowerShell 5.1 that loads [`windows/profile.ps1`](windows/profile.ps1) from
the clone, backs up existing profiles to `%LOCALAPPDATA%\dotfiles\backup\`,
and adds `configs\git\config` to the global Git config via `include.path`.
With `-Release` it also switches the clone to the newest signed release.
Machine-specific settings go into `Microsoft.PowerShell_profile.local.ps1`
next to `$PROFILE`; `$DotfilesWelcome = $false` and
`$DotfilesAutoUpdate = $false` there turn off the start message and the
update check.

Scoop and Chocolatey are no longer used; uninstall them if you do not need
them otherwise.

Machines with the old self-updating profile switch on their own: it downloads
[`windows/Microsoft.PowerShell_profile.ps1`](windows/Microsoft.PowerShell_profile.ps1),
which clones the repository to `~\.dotfiles`, changes to the newest signed
release and writes the loader in the next normal (not elevated) window. It
needs Git and GnuPG and tries again in the next window if something fails. The
`*.local.ps1` files stay in use, the old profiles are backed up.

#### Testing the Windows setup

`tools/new-windows-test-vm.ps1` creates a Hyper-V VM (Windows 11, nested virtualization for WSL) to try the scripts on a fresh Windows. Run it in an elevated PowerShell on the host:

```powershell
.\tools\new-windows-test-vm.ps1 -IsoPath C:\path\to\Win11.iso
```

Press a key at "Press any key to boot from CD or DVD", install Windows, then take a checkpoint (`Checkpoint-VM -Name shell-test-win11 -SnapshotName fresh`) to go back to before each test run.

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

The same rules, in `windows\update.ps1`: once per boot the profile starts it
hidden in the background (`-Auto`), and it needs GnuPG (`GnuPG.GnuPG` from
`configuration.winget`) to verify the tag. The result appears in the next
PowerShell window; the log is in `%LOCALAPPDATA%\dotfiles\update.log`.
`windows\update.ps1 -Now` checks by hand.

## License

MIT
