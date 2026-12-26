#!/usr/bin/env bash
#==============================================================================
# Set up the dotfiles on Linux (Arch, Ubuntu 26.04, WSL)
#==============================================================================
# Links ~/.profile, ~/.zshenv and ~/.zshrc into this checkout and creates the
# directories the configuration expects. Existing files are backed up first.
# Running it again changes nothing.
#
#   install.sh             link the files
#   install.sh --release   also switch to the newest signed release
#   install.sh --quiet     only print errors (for update.sh)
#------------------------------------------------------------------------------
set -euo pipefail

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
readonly DOTFILES_DIR

: "${XDG_CONFIG_HOME:=${HOME}/.config}"
: "${XDG_CACHE_HOME:=${HOME}/.cache}"
: "${XDG_DATA_HOME:=${HOME}/.local/share}"
: "${XDG_STATE_HOME:=${HOME}/.local/state}"

quiet=false
release=false

usage() {
    sed -n '2,12s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"
}

say() {
    [[ "${quiet}" == true ]] || printf '%s\n' "$*"
}

while (( $# > 0 )); do
    case "$1" in
        --quiet) quiet=true ;;
        --release) release=true ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

if [[ "${EUID}" -eq 0 ]]; then
    printf 'Run this as your normal user, not as root.\n' >&2
    exit 1
fi

# Before anything changes. Only for --release: the setup of Ubuntu installs these itself.
if [[ "${release}" == true ]]; then
    missing=()
    command -v git > /dev/null || missing+=(git)
    command -v gpg > /dev/null || missing+=(gnupg)
    command -v zsh > /dev/null || missing+=(zsh)
    if (( ${#missing[@]} > 0 )); then
        printf 'Nothing was changed, missing: %s. Install with:\n' "${missing[*]}" >&2
        if command -v pacman > /dev/null; then
            printf '  sudo pacman -S --needed %s\n' "${missing[*]}" >&2
        else
            printf '  sudo apt install %s\n' "${missing[*]}" >&2
        fi
        exit 1
    fi
fi

#------------------------------------------------------------------------------
# Directories
#------------------------------------------------------------------------------
# Not every program creates the folders of its files here by itself, such as
# zsh for its history or less.
mkdir -p \
    "${XDG_CONFIG_HOME}" "${XDG_CACHE_HOME}" "${XDG_DATA_HOME}" "${XDG_STATE_HOME}" \
    "${XDG_STATE_HOME}/history" \
    "${XDG_STATE_HOME}/dotfiles" \
    "${XDG_STATE_HOME}/python" \
    "${XDG_CACHE_HOME}/zsh" \
    "${XDG_CACHE_HOME}/less" \
    "${XDG_CONFIG_HOME}/zsh/completions" \
    "${XDG_CONFIG_HOME}/npm" \
    "${XDG_CONFIG_HOME}/kube"
# GnuPG refuses to work if others can read its directory.
if [[ ! -d "${XDG_DATA_HOME}/gnupg" ]]; then
    mkdir -p "${XDG_DATA_HOME}/gnupg"
    chmod 700 "${XDG_DATA_HOME}/gnupg"
fi

#------------------------------------------------------------------------------
# Links
#------------------------------------------------------------------------------
backup_dir="${XDG_STATE_HOME}/dotfiles/backup/$(date +%Y%m%d-%H%M%S)"

link() {
    local source="${DOTFILES_DIR}/$1" target="$2"
    if [[ -L "${target}" && "$(readlink -- "${target}")" == "${source}" ]]; then
        return 0
    fi
    if [[ -e "${target}" || -L "${target}" ]]; then
        mkdir -p "${backup_dir}"
        mv -- "${target}" "${backup_dir}/"
        say "Backed up: ${target} -> ${backup_dir}/"
    fi
    ln -s -- "${source}" "${target}"
    say "Linked:    ${target} -> ${source}"
}

link linux/profile "${HOME}/.profile"
link linux/zshenv "${HOME}/.zshenv"
link linux/zshrc "${HOME}/.zshrc"

# A ZDOTDIR set earlier made zsh look for .zshrc in ~/.config/zsh. There is none
# there now, and an old copy would be confusing.
if [[ -f "${XDG_CONFIG_HOME}/zsh/.zshrc" && ! -L "${XDG_CONFIG_HOME}/zsh/.zshrc" ]]; then
    say "Note: ${XDG_CONFIG_HOME}/zsh/.zshrc is no longer read and can be deleted."
fi

#------------------------------------------------------------------------------
# Release
#------------------------------------------------------------------------------
if [[ "${release}" == true ]]; then
    say ''
    say 'Trust anchor for updates (compare with the fingerprint in the README):'
    while IFS= read -r line; do
        [[ -z "${line}" || "${line}" == \#* ]] || say "  ${line}"
    done < "${DOTFILES_DIR}/keys/allowed-fingerprints"
    "${DOTFILES_DIR}/linux/update.sh" --first
fi

if [[ "${SHELL##*/}" != zsh ]]; then
    say ''
    say "The default shell is ${SHELL:-unknown}. Switch to zsh with: chsh -s \"\$(command -v zsh)\""
fi
say 'Done. Open a new shell for everything to take effect.'
