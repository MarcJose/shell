#!/usr/bin/env bash
#==============================================================================
# Ubuntu 26.04 LTS einrichten (nativ oder unter WSL)
#==============================================================================
# Richtet eine Entwicklungsumgebung ein: Pakete und Herstellerquellen, System-
# und SSH-Haertung, WSL-Einstellungen, Docker, Web-Stack (nginx, PHP-FPM,
# MariaDB, phpMyAdmin), Benutzerumgebung und Toolchains.
#
# Jedes Modul ist wiederholbar; ein zweiter Lauf aendert nichts mehr. Als
# normaler Benutzer mit sudo-Rechten aufrufen, nicht als root.
#
#   ubuntu.sh                  alle Module
#   ubuntu.sh --list           Module anzeigen
#   ubuntu.sh --only web,user  nur diese Module
#   ubuntu.sh --skip texlive   alle ausser diesen
#   ubuntu.sh --yes            nicht nachfragen, Vorgaben nehmen
#------------------------------------------------------------------------------
set -Eeuo pipefail
trap 'printf "\e[1;31mFEHLER\e[0m in %s:%s: %s\n" "${BASH_SOURCE[0]##*/}" "${LINENO}" "${BASH_COMMAND}" >&2' ERR

SETUP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DOTFILES_DIR="$(cd -- "${SETUP_DIR}/../.." && pwd -P)"
SETUP_FILES="${SETUP_DIR}/files"
readonly SETUP_DIR DOTFILES_DIR SETUP_FILES
export SETUP_DIR DOTFILES_DIR SETUP_FILES

# Die Module schreiben nach den Pfaden aus linux/profile (XDG, CARGO_HOME,
# NVM_DIR, GNUPGHOME, ...), auch beim ersten Lauf aus einer frischen bash.
# shellcheck source=../profile
. "${DOTFILES_DIR}/linux/profile"
# Die profile setzt umask 027; Dateien unter /etc muessen fuer Dienste lesbar sein.
umask 022

# "befehl | write_file" soll FILE_CHANGED in dieser Shell setzen, nicht in
# einer Subshell.
shopt -s lastpipe
ASSUME_YES=false
FILE_CHANGED=false
WARNINGS=()
# shellcheck source=lib.sh
. "${SETUP_DIR}/lib.sh"

#------------------------------------------------------------------------------
# Module
#------------------------------------------------------------------------------
# Reihenfolge ist Abhaengigkeit: Quellen vor Paketen, Pakete vor Diensten.
MODULES=(base repos packages texlive tools system ssh wsl docker web ibm-odbc user toolchains)

usage() { sed -n '3,17{/^#===/d;s/^# \{0,1\}//p}' "${BASH_SOURCE[0]}"; }

only=''
skip=''
while (( $# > 0 )); do
    case "$1" in
        --only) only="${2:?--only braucht eine Liste}"; shift ;;
        --skip) skip="${2:?--skip braucht eine Liste}"; shift ;;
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
# Vorbedingungen
#------------------------------------------------------------------------------
[[ "${EUID}" -ne 0 ]] || die 'Bitte als normaler Benutzer mit sudo-Rechten starten, nicht als root.'
[[ -r /etc/os-release ]] || die '/etc/os-release fehlt.'
# shellcheck disable=SC1091
. /etc/os-release
UBUNTU_CODENAME="${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
export UBUNTU_CODENAME
if [[ "${ID:-}" != ubuntu || "${VERSION_ID:-}" != 26.04 ]]; then
    warn "Gebaut fuer Ubuntu 26.04, gefunden: ${PRETTY_NAME:-unbekannt}."
    confirm 'Trotzdem fortfahren?' n || exit 1
fi

IS_WSL=false
if [[ -n "${WSL_DISTRO_NAME:-}" || -e /proc/sys/fs/binfmt_misc/WSLInterop ]] || grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
    IS_WSL=true
fi
export IS_WSL

SETUP_USER="$(id -un)"
export SETUP_USER

for module in "${MODULES[@]}"; do
    [[ -r "${SETUP_DIR}/ubuntu/${module}.sh" ]] || die "Modul fehlt: ${module}"
done
for module in ${only//,/ } ${skip//,/ }; do
    [[ " ${MODULES[*]} " == *" ${module} "* ]] || die "Unbekanntes Modul: ${module} (siehe --list)"
done

log "Ubuntu ${VERSION_ID:-?} (${UBUNTU_CODENAME}), WSL: ${IS_WSL}, Benutzer: ${SETUP_USER}"
sudo -v
# sudo-Zeitstempel frisch halten, solange das Setup laeuft.
while sleep 50; do sudo -n -v 2>/dev/null || exit; done &
SUDO_KEEPALIVE=$!
trap 'kill "${SUDO_KEEPALIVE}" 2>/dev/null || true' EXIT

#------------------------------------------------------------------------------
# Ausfuehren
#------------------------------------------------------------------------------
for module in "${MODULES[@]}"; do
    selected "${module}" || continue
    log "Modul ${module}"
    # shellcheck source=/dev/null
    . "${SETUP_DIR}/ubuntu/${module}.sh"
done

log 'Fertig.'
if (( ${#WARNINGS[@]} > 0 )); then
    printf '\nHinweise aus diesem Lauf:\n'
    printf '  - %s\n' "${WARNINGS[@]}"
fi
cat <<EOF

Naechste Schritte:
  1. $( [[ "${IS_WSL}" == true ]] && echo 'WSL neu starten: in PowerShell "wsl --shutdown"' || echo 'Neu anmelden (Gruppen, Standard-Shell)' )
  2. Oeffentliche SSH- und GPG-Schluessel bei GitHub, GitLab usw. hinterlegen
  3. Git-Identitaet in ${XDG_CONFIG_HOME}/git/config eintragen (user.name,
     user.email, user.signingkey; Schluessel: gpg --list-secret-keys --keyid-format=long)
  4. Optional Ubuntu Pro (ESM): https://ubuntu.com/pro/subscribe
EOF
