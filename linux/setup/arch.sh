#!/usr/bin/env bash
#==============================================================================
# Set up Arch Linux (native or on WSL)
#==============================================================================
# Sets up the same development environment as ubuntu.sh: packages, also from the AUR,
# system and SSH hardening, WSL settings, Docker, a web stack (nginx, PHP-FPM, MariaDB,
# phpMyAdmin), the user environment, toolchains, security tools,
# Claude Code and the Copilot CLI.
#
# Every module can run again; a second run changes nothing. Start it as a normal
# user with sudo rights, not as root.
#
#   arch.sh                    all modules
#   arch.sh --list             show the modules
#   arch.sh --only web,user    only these modules
#   arch.sh --yes              ask nothing, take the defaults
#------------------------------------------------------------------------------
set -Eeuo pipefail
trap 'printf "\e[1;31mERROR\e[0m in %s:%s: %s\n" "${BASH_SOURCE[0]##*/}" "${LINENO}" "${BASH_COMMAND}" >&2' ERR

SETUP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DOTFILES_DIR="$(cd -- "${SETUP_DIR}/../.." && pwd -P)"
readonly SETUP_DIR DOTFILES_DIR

SETUP_DISTRO=arch
MODULES=(packages aur system ssh wsl docker web ibm-odbc user toolchains security ai pentest apps)

usage() { sed -n '3,16{/^#===/d;s/^# \{0,1\}//p}' "${BASH_SOURCE[0]}"; }

# Called after /etc/os-release was read.
check_system() {
    [[ "${ID:-}" == arch ]] || die "Made for Arch Linux, found: ${PRETTY_NAME:-unknown}."
}

next_steps() {
    cat <<EOF

Next steps:
  1. $( [[ "${IS_WSL}" == true ]] && echo 'Restart WSL: "wsl --shutdown" in PowerShell' || echo 'Log in again (groups, default shell)' )
  2. Add your public SSH and GPG keys to GitHub, GitLab and so on
  3. Enter your Git identity in ${XDG_CONFIG_HOME}/git/config (user.name,
     user.email, user.signingkey; keys: gpg --list-secret-keys --keyid-format=long)
EOF
}

# shellcheck source=run.sh
. "${SETUP_DIR}/run.sh"
