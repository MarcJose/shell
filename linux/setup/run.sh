# shellcheck shell=bash
#==============================================================================
# Runs the modules of a setup; ubuntu.sh and arch.sh source this at their end
#==============================================================================
# They set SETUP_DISTRO and MODULES, and define usage, check_system and next_steps. A
# module is in the folder of the distribution, or in common/ if both use it.
SETUP_FILES="${SETUP_DIR}/files"
readonly SETUP_FILES
export SETUP_DIR DOTFILES_DIR SETUP_FILES

# The modules write to the paths of linux/profile (XDG, CARGO_HOME, NVM_DIR,
# GNUPGHOME, ...), also on the first run from a fresh bash.
# shellcheck source=../profile
. "${DOTFILES_DIR}/linux/profile"
# The profile leaves out folders that do not exist, and loads only once for each terminal. The
# modules look for programs that they put here.
mkdir -p "${HOME}/.local/bin"
[[ ":${PATH}:" == *":${HOME}/.local/bin:"* ]] || PATH="${HOME}/.local/bin:${PATH}"
# The profile sets umask 027; services have to read the files below /etc.
umask 022

# "command | write_file" has to set FILE_CHANGED in this shell, not in a subshell.
shopt -s lastpipe
ASSUME_YES=false
FILE_CHANGED=false
WARNINGS=()
# shellcheck source=lib.sh
. "${SETUP_DIR}/lib.sh"

module_file() {
    local file
    for file in "${SETUP_DIR}/${SETUP_DISTRO}/$1.sh" "${SETUP_DIR}/common/$1.sh"; do
        [[ -r "${file}" ]] && { printf '%s\n' "${file}"; return 0; }
    done
    return 1
}

only=''
skip=''
while (( $# > 0 )); do
    case "$1" in
        --only) only="${2:?--only needs a list}"; shift ;;
        --skip) skip="${2:?--skip needs a list}"; shift ;;
        --yes|-y) ASSUME_YES=true ;;
        --list)
            for module in "${MODULES[@]}"; do
                printf '%-12s %s\n' "${module}" "$(sed -n '2s/^# *//p' "$(module_file "${module}")")"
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
check_system

IS_WSL=false
if [[ -n "${WSL_DISTRO_NAME:-}" || -e /proc/sys/fs/binfmt_misc/WSLInterop ]] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
    IS_WSL=true
fi
export IS_WSL

SETUP_USER="$(id -un)"
export SETUP_USER

for module in "${MODULES[@]}"; do
    module_file "${module}" >/dev/null || die "Missing module: ${module}"
done
for module in ${only//,/ } ${skip//,/ }; do
    [[ " ${MODULES[*]} " == *" ${module} "* ]] || die "Unknown module: ${module} (see --list)"
done

log "${PRETTY_NAME:-Linux}, WSL: ${IS_WSL}, user: ${SETUP_USER}"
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
    . "$(module_file "${module}")"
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
next_steps
