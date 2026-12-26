#!/usr/bin/env bash
#==============================================================================
# Set up Ubuntu 26.04 LTS (native or on WSL)
#==============================================================================
# Sets up a development environment: packages and vendor sources, system and SSH
# hardening, WSL settings, Docker, a web stack (nginx, PHP-FPM, MariaDB,
# phpMyAdmin), the user environment and toolchains.
#
# Every module can run again; a second run changes nothing. Start it as a normal
# user with sudo rights, not as root.
#
#   ubuntu.sh                  all modules
#   ubuntu.sh --list           show the modules
#   ubuntu.sh --only web,user  only these modules
#   ubuntu.sh --skip texlive   all but these
#   ubuntu.sh --yes            ask nothing, take the defaults
#------------------------------------------------------------------------------
set -Eeuo pipefail
trap 'printf "\e[1;31mERROR\e[0m in %s:%s: %s\n" "${BASH_SOURCE[0]##*/}" "${LINENO}" "${BASH_COMMAND}" >&2' ERR

SETUP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DOTFILES_DIR="$(cd -- "${SETUP_DIR}/../.." && pwd -P)"
SETUP_FILES="${SETUP_DIR}/files"
readonly SETUP_DIR DOTFILES_DIR SETUP_FILES
export SETUP_DIR DOTFILES_DIR SETUP_FILES

# The modules write to the paths of linux/profile (XDG, CARGO_HOME, NVM_DIR,
# GNUPGHOME, ...), also on the first run from a fresh bash.
# shellcheck source=../profile
. "${DOTFILES_DIR}/linux/profile"
# The profile sets umask 027; services have to read the files below /etc.
umask 022

# "command | write_file" has to set FILE_CHANGED in this shell, not in a subshell.
shopt -s lastpipe
ASSUME_YES=false
FILE_CHANGED=false
WARNINGS=()
# shellcheck source=lib.sh
. "${SETUP_DIR}/lib.sh"

#------------------------------------------------------------------------------
# Modules
#------------------------------------------------------------------------------
# The order is the dependency: sources before packages, packages before services.
MODULES=(base repos packages texlive tools system ssh wsl docker web ibm-odbc user toolchains)

usage() { sed -n '3,17{/^#===/d;s/^# \{0,1\}//p}' "${BASH_SOURCE[0]}"; }

only=''
skip=''
while (( $# > 0 )); do
    case "$1" in
        --only) only="${2:?--only needs a list}"; shift ;;
        --skip) skip="${2:?--skip needs a list}"; shift ;;
        --yes|-y) ASSUME_YES=true ;;
        --list)
            for module in "${MODULES[@]}"; do
                printf '%-12s %s\n' "${module}" "$(sed -n '2s/^# *//p' "${SETUP_DIR}/ubuntu/${module}.sh")"
            done
            exit 0
            ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done

selected() {
    local module="$1"
    if [[ -n "${only}" ]]; then
        [[ ",${only}," == *",${module},"* ]]
    else
        [[ ",${skip}," != *",${module},"* ]]
    fi
}

#------------------------------------------------------------------------------
# Requirements
#------------------------------------------------------------------------------
[[ "${EUID}" -ne 0 ]] || die 'Run this as a normal user with sudo rights, not as root.'
[[ -r /etc/os-release ]] || die '/etc/os-release is missing.'
# shellcheck disable=SC1091
. /etc/os-release
UBUNTU_CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
export UBUNTU_CODENAME
if [[ "${ID:-}" != ubuntu || "${VERSION_ID:-}" != 26.04 ]]; then
    warn "Made for Ubuntu 26.04, found: ${PRETTY_NAME:-unknown}."
    confirm 'Continue anyway?' n || exit 1
fi

IS_WSL=false
if [[ -n "${WSL_DISTRO_NAME:-}" || -e /proc/sys/fs/binfmt_misc/WSLInterop ]] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
    IS_WSL=true
fi
export IS_WSL

SETUP_USER="$(id -un)"
export SETUP_USER

for module in "${MODULES[@]}"; do
    [[ -r "${SETUP_DIR}/ubuntu/${module}.sh" ]] || die "Missing module: ${module}"
done
for module in ${only//,/ } ${skip//,/ }; do
    [[ " ${MODULES[*]} " == *" ${module} "* ]] || die "Unknown module: ${module} (see --list)"
done

log "Ubuntu ${VERSION_ID:-?} (${UBUNTU_CODENAME}), WSL: ${IS_WSL}, user: ${SETUP_USER}"
sudo -v
# Keep the sudo timestamp fresh while the setup runs.
while sleep 50; do sudo -n -v 2>/dev/null || exit; done &
SUDO_KEEPALIVE=$!
trap 'kill "${SUDO_KEEPALIVE}" 2>/dev/null || true' EXIT

#------------------------------------------------------------------------------
# Run
#------------------------------------------------------------------------------
for module in "${MODULES[@]}"; do
    selected "${module}" || continue
    log "Module ${module}"
    # shellcheck source=/dev/null
    . "${SETUP_DIR}/ubuntu/${module}.sh"
done

# Last, as it replaces the files of the setup.
if selected user; then
    log 'Signed release'
    use_release
fi

log 'Done.'
if (( ${#WARNINGS[@]} > 0 )); then
    printf '\nNotes from this run:\n'
    printf '  - %s\n' "${WARNINGS[@]}"
fi
cat <<EOF

Next steps:
  1. $( [[ "${IS_WSL}" == true ]] && echo 'Restart WSL: "wsl --shutdown" in PowerShell' || echo 'Log in again (groups, default shell)' )
  2. Add your public SSH and GPG keys to GitHub, GitLab and so on
  3. Enter your Git identity in ${XDG_CONFIG_HOME}/git/config (user.name,
     user.email, user.signingkey; keys: gpg --list-secret-keys --keyid-format=long)
  4. Optional Ubuntu Pro (ESM): https://ubuntu.com/pro/subscribe
EOF
