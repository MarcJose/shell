# shell

[![CI](https://github.com/MarcJose/shell/actions/workflows/ci.yml/badge.svg?branch=main&event=push)](https://github.com/MarcJose/shell/actions/workflows/ci.yml?query=branch%3Amain)
[![Security](https://github.com/MarcJose/shell/actions/workflows/security.yml/badge.svg?branch=main)](https://github.com/MarcJose/shell/actions/workflows/security.yml?query=branch%3Amain)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/MarcJose/shell/badge)](https://scorecard.dev/viewer/?uri=github.com/MarcJose/shell)
[![License: MIT](https://img.shields.io/github/license/MarcJose/shell)](LICENSE)

shell holds the configuration of zsh and PowerShell, and the scripts that set up a whole development
machine around it. It runs on Arch Linux, Ubuntu 26.04 LTS, both of them in WSL, and Windows 11.

## What it does

- **Shares one zsh configuration.** Arch, Ubuntu and WSL use the same files, with a small addition
  for each system.
- **Links instead of copying.** Your home folder points into a local clone, so `git` shows every
  change.
- **Updates only to signed releases.** Once per boot it looks for a new release tag, and installs it
  only if its signature comes from a known key.
- **Keeps your own settings.** Local files are for what belongs to one machine, and are never
  overwritten. Replaced files are backed up first.
- **Keeps the home folder tidy.** As many tools as possible use the XDG directories.
- **Sets up machines.** Packages, hardening, Docker, a web stack and toolchains on Ubuntu; apps,
  settings and WSL on Windows. Every step can run again.

These are the settings of one person, not a general framework. Read what a script does before you run it, or fork the
repository and change it to your taste.

## Install

This sets up the shell only, and installs no programs. To set up a whole machine, which brings
everything else, follow [docs/usage.md](docs/usage.md) instead: there you need only Git to begin with.

On Linux and WSL, you need Git, GnuPG and zsh:

```sh
sudo apt install git gnupg zsh               # Ubuntu
sudo pacman -S --needed git gnupg zsh        # Arch Linux
```

```sh
git clone https://github.com/MarcJose/shell.git ~/.local/share/dotfiles
~/.local/share/dotfiles/linux/install.sh --release
```

A fresh Arch Linux in WSL has no normal user yet:
[docs/usage.md](docs/usage.md#arch-linux-in-wsl) has the first steps.

On Windows, you need Git and GnuPG. In a normal PowerShell window:

```powershell
winget install --id Git.Git --exact --source winget
winget install --id GnuPG.GnuPG --exact --source winget
$env:Path += ";$env:ProgramFiles\Git\cmd"
```

```powershell
git clone https://github.com/MarcJose/shell.git "$HOME\.dotfiles"
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
& "$HOME\.dotfiles\windows\install.ps1" -Release
```

Both print the fingerprint of the key that signs the releases. Compare it with this one:

```text
2087 2A65 CEE6 033D CCD6  CA3A 32CA 43F6 C747 6822
```

[docs/usage.md](docs/usage.md) also describes how old installations switch to the new version.

## Documentation

- [docs/usage.md](docs/usage.md): installation, machine setup, local settings and updates
- [docs/architecture.md](docs/architecture.md): the files, and how they work together
- [docs/releases.md](docs/releases.md): what a release is, and how to check it
- [CHANGELOG.md](CHANGELOG.md): what changed in each release
- [CONTRIBUTING.md](CONTRIBUTING.md): testing and submitting changes
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md): how to treat each other
- [SECURITY.md](SECURITY.md): reporting vulnerabilities privately

## License

MIT, see [LICENSE](LICENSE). The copyright of each file is in its header or in `REUSE.toml`.
