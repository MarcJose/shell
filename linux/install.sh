#!/usr/bin/env bash
#==============================================================================
# Dotfiles fuer Linux einrichten (Arch, Ubuntu 26.04, WSL)
#==============================================================================
# Verlinkt ~/.profile, ~/.zshenv und ~/.zshrc in diesen Checkout und legt die
# Verzeichnisse an, die die Konfiguration erwartet. Vorhandene Dateien werden
# vorher gesichert. Mehrfaches Ausfuehren aendert nichts.
#
#   install.sh             verlinken
#   install.sh --release   zusaetzlich auf das neueste signierte Release wechseln
#   install.sh --quiet     nur Fehler ausgeben (fuer update.sh)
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
        *) printf 'Unbekannte Option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

if [[ "${EUID}" -eq 0 ]]; then
    printf 'Bitte als normaler Benutzer ausfuehren, nicht als root.\n' >&2
    exit 1
fi

#------------------------------------------------------------------------------
# Verzeichnisse
#------------------------------------------------------------------------------
# Programme legen ihre Dateien hier nicht immer selbst an (z. B. die
# zsh-History oder less).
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
# GnuPG verweigert die Arbeit, wenn sein Verzeichnis fuer andere lesbar ist.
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
        say "Gesichert: ${target} -> ${backup_dir}/"
    fi
    ln -s -- "${source}" "${target}"
    say "Verlinkt:  ${target} -> ${source}"
}

link linux/profile "${HOME}/.profile"
link linux/zshenv "${HOME}/.zshenv"
link linux/zshrc "${HOME}/.zshrc"

# Ein frueher gesetztes ZDOTDIR liess zsh in ~/.config/zsh nach der .zshrc
# suchen. Dort liegt keine; eine alte Kopie waere verwirrend.
if [[ -f "${XDG_CONFIG_HOME}/zsh/.zshrc" && ! -L "${XDG_CONFIG_HOME}/zsh/.zshrc" ]]; then
    say "Hinweis: ${XDG_CONFIG_HOME}/zsh/.zshrc wird nicht mehr gelesen und kann weg."
fi

#------------------------------------------------------------------------------
# Release
#------------------------------------------------------------------------------
if [[ "${release}" == true ]]; then
    say ''
    say 'Vertrauensanker fuer Updates (mit dem Fingerprint im README vergleichen):'
    while IFS= read -r line; do
        [[ -z "${line}" || "${line}" == \#* ]] || say "  ${line}"
    done < "${DOTFILES_DIR}/keys/allowed-fingerprints"
    "${DOTFILES_DIR}/linux/update.sh" --first
fi

if [[ "${SHELL##*/}" != zsh ]]; then
    say ''
    say "Standard-Shell ist ${SHELL:-unbekannt}. Wechsel zu zsh mit: chsh -s \"\$(command -v zsh)\""
fi
say 'Fertig. Neue Shell oeffnen, damit alles greift.'
