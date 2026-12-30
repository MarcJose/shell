# Architecture

The repository has three parts: the configuration of the shells, the scripts that link and update
it, and the setup of whole machines. The files in the home folder only lead into the clone.

## The files

| Path | Holds |
|---|---|
| `linux/profile` | `~/.profile`: the environment only, in POSIX sh, without network or aliases |
| `linux/zshenv` | `~/.zshenv`: loads `~/.profile` for zsh and turns off Ubuntu's own `compinit` |
| `linux/zshrc` | `~/.zshrc`: options, completion, plugins, keys and prompt |
| `linux/shell/*.sh` | shared functions and aliases for fzf, Git, AWS, Terraform and the system |
| `linux/os/*.sh` | package management of Arch and Ubuntu, and the specifics of WSL |
| `linux/install.sh`, `linux/update.sh` | links and signed updates |
| `linux/migrate.zsh` | the switch of old installations |
| `linux/setup/` | the setups of Ubuntu and Arch: modules, package lists and templates |
| `windows/profile.ps1` | the PowerShell profile |
| `windows/install.ps1`, `windows/update.ps1` | the profile loader and signed updates |
| `windows/setup.ps1`, `windows/user.ps1` | the setup of Windows, for the machine and for the user |
| `windows/wsl.ps1` | the choice of the WSL distribution, for `user.ps1` |
| `windows/configuration.winget` | the packages of the Windows setup |
| `configs/git/config` | shared Git settings, included by the user's own configuration |
| `keys/` | the public signing key and the list of allowed fingerprints |
| `tests/` | the checks, see [CONTRIBUTING.md](../CONTRIBUTING.md) |

`archlinux/`, `ubuntu/` and `wsl-ubuntu/` hold only a link to `linux/migrate.zsh`, as old
installations still download their files from there. `windows/Microsoft.PowerShell_profile.ps1` does
the same for Windows.

## How a shell starts on Linux

1. zsh reads `~/.zshenv`, which loads `~/.profile`. A variable remembers that, so child processes
   inherit the environment instead of building it again.
2. An interactive zsh reads `~/.zshrc`. It resolves its own link to find the repository, and reads
   `/etc/os-release` to find the system.
3. It loads `linux/shell/*.sh`, then the file in `linux/os/`, then sets up zsh itself.
4. At the end come `~/.profile.local` (again, as child processes inherit no aliases) and
   `~/.zshrc.local`, the check for updates in the background, and the welcome message.

## How an update decides

`linux/update.sh` and `windows/update.ps1` follow the same rules. They switch to the newest tag `v*`
only if all of this holds:

- The clone is on a release tag and has no local changes. A clone on a branch is a development
  checkout and stays as it is.
- The new tag builds on the installed one, so nobody can go back to another history.
- The tag has a valid signature by a key listed in `keys/allowed-fingerprints`.

The key and the list come from the installed release, which is already verified, never from what was
just downloaded. A new key therefore becomes valid only through a release that is still signed with
an old one. The signature is checked in an empty keyring, so the keys of the user do not count.

## How an old installation switches

Earlier versions copied their files from `main` once per boot. That copy now brings
`linux/migrate.zsh` or its counterpart for Windows. The next terminal clones the repository, runs the
update with its first release, and links the new files.

While the clone is not verified, a marker file outside of it says so. If anything goes wrong, the
clone is deleted, the old environment stays, and the next terminal tries again. The link or loader is
written only after a valid signature, and so proves that the switch is complete.

## The setups of Ubuntu and Arch

`linux/setup/ubuntu.sh` and `arch.sh` name their modules in a fixed order: package sources before
packages, and packages before services. `run.sh` runs them, from the folder of the distribution or from
`common/`, which has what both use; there, `docker-config.sh` and `web-site.sh` are parts of modules. The modules share the functions of
`linux/setup/lib.sh`, which change only what is not right yet. Templates are in
`linux/setup/files/`, with placeholders such as `@USER@`.

## The setup of Windows

`windows/setup.ps1` needs an elevated window and changes the machine. `windows/user.ps1` runs in a
normal window after the restart and changes the user's settings. A failing step is reported at the
end and does not stop the others.

The scripts work in Windows PowerShell 5.1, which every Windows brings, and in PowerShell 7. They
have ASCII characters only, as 5.1 reads files without a byte order mark in the local code page.
