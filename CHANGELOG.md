# Changelog

All notable changes to shell. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.1] - 2026-12-30

### Fixed

- `Update-AllSoftware` keeps the window with admin rights open until you close it. Before, it closed at the
  end, so nobody saw the result or an error. It also works if `sudo` of Windows is turned off.
- On Linux, new terminals no longer start in a folder that a script only used internally, such as
  `startup-scripts` of Safe Chain.

## [1.2.0] - 2026-12-30

### Added

- On Linux, open terminals say at the next prompt that an update was installed, and that `exec zsh`
  loads it. Before, only the next terminal showed the update.
- `linux/setup/arch.sh` sets up a whole Arch machine, native or in WSL, with the same as the setup of
  Ubuntu. What Arch does not have comes from the AUR.
- The setups of Ubuntu and Arch install Gitleaks, TruffleHog, Semgrep, Safe Chain, Claude Code and the
  GitHub Copilot CLI.
- They also install tools for Kubernetes and clouds (Helm, Argo CD, `kubeseal`, Azure CLI, Vault, `cosign`,
  `crane`), checks (`actionlint`, `zizmor`, `shellcheck`, Vale, `pre-commit`, Grype, OSV-Scanner, Snyk, Lynis,
  `ssh-audit`), `uv`, CMake, `sccache`, PostgreSQL, k6, `restic`, `glow`, the GitHub CLI and more.
- The new module `pentest` installs Metasploit, ZAP, sqlmap, Nikto, Nuclei and ffuf, and `apps` installs
  browsers. Leave them out with `--skip pentest,apps`.

### Changed

- In WSL, `ssh`, `scp` and `sftp` are the programs of Linux if a socket leads to the SSH agent of
  Windows. They read `~/.ssh/config` and `known_hosts` of WSL, no longer those of Windows. Git still
  uses `ssh.exe`. With `IdentitiesOnly yes`, as after the setup of Ubuntu, they need the public key
  in WSL.
- A new `~/.ssh/config` allows only post-quantum key exchange, on Linux and Windows, and reads your own
  hosts from `~/.ssh/config.local`. An existing one stays as it is.
- The SSH server allows only post-quantum key exchange as well. Clients older than OpenSSH 8.5 cannot
  log in any more. On Arch it also has an ML-DSA host key.
- The settings of the SSH server are in `10-hardening.conf`, before those of cloud images, which could
  turn on passwords again. An RSA host key below 4096 bits and an ECDSA one below 521 are
  replaced, so clients that know them warn once.
- `Update-AllSoftware` starts in a normal window and asks for admin rights only for Windows and the packages of
  the machine. Before, it ran as administrator, where winget cannot update some packages of the user.
- On Arch, `update` also updates packages from the AUR that end in `-git`.

### Removed

- The setup of Ubuntu no longer installs TeX Live, OpenTofu, Deno, Bun, `debsecan`, `debsums`,
  `logwatch`, `needrestart` and `unattended-upgrades`. What is already installed stays.

### Fixed

- On Windows, the setup installs `zoxide`, `ripgrep`, `bat`, `git-crypt` and `npiperelay`. Before,
  winget refused them in the elevated window of `setup.ps1`; now `user.ps1` installs them.
- The setup of Ubuntu goes on if a vendor does not answer, and reports what is missing. Before, it
  stopped, for example at HashiCorp.
- In WSL, `plocate` leaves out the drives of Windows. Before, its installation read all of `C:`.
- In WSL, programs reach the tunnels of `ssh -L`. Before, they listened on the localhost of Windows.
- In WSL, the relay to the SSH agent of Windows also starts if the `PATH` of Windows is not in WSL, as
  after the setup of Ubuntu, and if another distribution has one already. With systemd, it no longer
  breaks after the start of WSL.

## [1.1.0] - 2026-12-29

### Added

- `windows/user.ps1` asks whether you want Ubuntu or Arch Linux in WSL, and names the next steps for
  each. `-Distribution` chooses without a question.

### Fixed

- On Arch Linux, `update` and `upgrade` skip programs that are not installed, such as `pkgfile` and
  `reflector`. Before, `upgrade` stopped at the first one.
- Arch Linux in WSL gets the aliases for pacman again. `update`, `finstall` and others called `apt`
  there, and `mirror-update`, `pacclean` and `build` were missing.
- Every new terminal reads `~/.profile.local` again. Since 1.0.0, its aliases and functions were
  missing, and changes to it needed a new login.
- The documentation has the first steps for Arch Linux in WSL, which starts without a normal user.
- The setup of Ubuntu in WSL prints all of its messages in English.

## [1.0.2] - 2026-12-27

### Fixed

- The welcome message fits into the terminal. It names each graphics card on a line of its own, with
  its short name.

## [1.0.1] - 2026-12-26

### Fixed

- `linux/setup/ubuntu.sh` switches a fresh clone to the newest signed release. Before, machines set up
  with it never updated themselves. Turn it on for those with `linux/install.sh --release`.
- `linux/install.sh --release` names missing programs before it changes anything. Without GnuPG, it
  stopped halfway without a message.
- The documentation says which programs you need beforehand, and how to install them.

## [1.0.0] - 2026-12-26

### Added

- Automatic updates to GPG-signed release tags only.
- Installations with the old self-updating profiles switch to the new version on their own.
- Modular machine setup for Ubuntu 26.04 and WSL, and a two-step setup for Windows 11.

### Changed

- One shared zsh configuration for Arch, Ubuntu and WSL, linked from a local clone.
- Comments, messages and documentation are in English.

### Removed

- The copies in `archlinux/`, `ubuntu/` and `wsl-ubuntu/`; only a link for the switch is left there.
