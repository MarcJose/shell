#!/usr/bin/env bash
#==============================================================================
# Dotfiles auf das neueste signierte Release aktualisieren
#==============================================================================
# Wechselt nur auf ein Tag v*, das mit einem der Schluessel aus
# keys/allowed-fingerprints signiert ist. Schluessel und Fingerprints kommen
# aus dem gerade installierten (also bereits geprueften) Stand, nie aus dem,
# was gerade heruntergeladen wurde. Ein neuer Schluessel wird deshalb erst
# mit einem Release gueltig, das noch mit einem alten signiert ist.
#
#   update.sh --now    pruefen und aktualisieren, mit Ausgabe
#   update.sh --auto   wie --now, aber still und hoechstens einmal je Boot;
#                      Ergebnisse landen als Hinweis in der naechsten Shell
#   update.sh --first  erster Wechsel eines frischen Klons auf ein Release
#                      (von install.sh --release); vertraut dem Schluessel
#                      im Klon, also vorher den Fingerprint vergleichen
#
# Uebersprungen wird, wenn der Checkout auf einem Branch statt losgeloest auf
# einem Release-Tag steht oder lokale Aenderungen hat (Entwicklungs-Checkout).
#------------------------------------------------------------------------------
set -euo pipefail

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
readonly DOTFILES_DIR
STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
readonly STATE_DIR

mode=''
case "${1:-}" in
    --now) mode=now ;;
    --auto) mode=auto ;;
    --first) mode=first ;;
    -h|--help) sed -n '2,20s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) printf 'Aufruf: %s --now|--auto|--first\n' "$0" >&2; exit 2 ;;
esac

mkdir -p "${STATE_DIR}"

log() {
    printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "${STATE_DIR}/update.log"
    [[ "${mode}" != auto ]] && printf '%s\n' "$*"
    return 0
}

# Fuer die naechste interaktive Shell (siehe linux/zshrc).
notice() {
    log "$*"
    [[ "${mode}" == auto ]] && printf '[dotfiles] %s\n' "$*" >> "${STATE_DIR}/notice"
    return 0
}

# Nur ein Lauf gleichzeitig, auch wenn viele Shells auf einmal starten.
exec 9> "${STATE_DIR}/update.lock"
flock -n 9 || exit 0

if [[ "${mode}" == auto ]]; then
    boot_id="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
    if [[ -n "${boot_id}" && -r "${STATE_DIR}/last-boot" && "$(< "${STATE_DIR}/last-boot")" == "${boot_id}" ]]; then
        exit 0
    fi
    # Vorab merken: Auch ohne Netz wird es in diesem Boot nicht erneut versucht.
    printf '%s\n' "${boot_id}" > "${STATE_DIR}/last-boot"
fi

cd -- "${DOTFILES_DIR}"

#------------------------------------------------------------------------------
# Nur Release-Checkouts ohne lokale Aenderungen
#------------------------------------------------------------------------------
# Ein Release-Checkout steht losgeloest (detached) auf einem Tag v*. Wer auf
# einem Branch arbeitet, entwickelt; dort wird nie umgeschaltet.
current_tag="$(git describe --exact-match --tags --match 'v*' HEAD 2>/dev/null || true)"
if [[ "${mode}" != first ]] && { [[ -z "${current_tag}" ]] || git symbolic-ref -q HEAD >/dev/null; }; then
    log 'Kein Release-Checkout (Branch statt Tag v*), kein Update.'
    exit 0
fi
# Erster Wechsel von einem Branch: auch dann auschecken, wenn der Branch schon
# genau auf dem neuesten Tag steht, sonst bliebe der Klon auf dem Branch.
if [[ "${mode}" == first ]] && git symbolic-ref -q HEAD >/dev/null; then
    current_tag=''
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    notice "Lokale Aenderungen in ${DOTFILES_DIR}, Update auf neues Release uebersprungen."
    exit 0
fi

#------------------------------------------------------------------------------
# Neue Tags holen
#------------------------------------------------------------------------------
# Nur Tags, nichts sonst; --force, falls ein Tag umgehaengt wurde. Ob es
# gueltig ist, entscheidet danach allein die Signatur.
if ! timeout 60 git -c credential.interactive=never fetch --quiet --force --no-write-fetch-head \
        origin '+refs/tags/v*:refs/tags/v*' 2>>"${STATE_DIR}/update.log"; then
    log 'Abrufen der Tags fehlgeschlagen (offline?).'
    exit 0
fi

latest_tag="$(git tag --list 'v*' --sort=-v:refname | head -n 1)"
if [[ -z "${latest_tag}" ]]; then
    log 'Es gibt noch kein Release (Tag v*).'
    exit 0
fi
if [[ "${latest_tag}" == "${current_tag}" ]]; then
    log "Aktuell: ${current_tag}"
    exit 0
fi

# Nur vorwaerts: Das neue Release muss auf dem installierten aufbauen.
if [[ -n "${current_tag}" ]] && ! git merge-base --is-ancestor HEAD "${latest_tag}^{commit}"; then
    notice "WARNUNG: ${latest_tag} baut nicht auf ${current_tag} auf, nicht installiert."
    exit 1
fi

#------------------------------------------------------------------------------
# Signatur pruefen
#------------------------------------------------------------------------------
# Eigener, leerer Schluesselbund: Es zaehlt nur der mitgelieferte Schluessel,
# nicht das, was zufaellig im Schluesselbund des Benutzers liegt.
gnupg_home="$(mktemp -d)"
trap 'rm -rf -- "${gnupg_home}"' EXIT
chmod 700 "${gnupg_home}"
GNUPGHOME="${gnupg_home}" gpg --batch --quiet --import "${DOTFILES_DIR}/keys/dotfiles-signing-key.asc" 2>/dev/null

if ! status="$(GNUPGHOME="${gnupg_home}" git -c gpg.format=openpgp -c gpg.program=gpg \
        verify-tag --raw "${latest_tag}" 2>&1)"; then
    notice "WARNUNG: Signatur von ${latest_tag} ungueltig oder fehlt, nicht installiert."
    exit 1
fi

# VALIDSIG <Unterschluessel> ... <Primaerschluessel> (11. Feld nach dem Praefix)
signer="$(printf '%s\n' "${status}" | awk '$1 == "[GNUPG:]" && $2 == "VALIDSIG" { print $12; exit }')"
if [[ -z "${signer}" ]] || ! grep -qxF -- "${signer}" "${DOTFILES_DIR}/keys/allowed-fingerprints"; then
    notice "WARNUNG: ${latest_tag} ist mit einem unbekannten Schluessel (${signer:-keiner}) signiert, nicht installiert."
    exit 1
fi
if printf '%s\n' "${status}" | grep -qE '^\[GNUPG:\] (BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG|ERRSIG)'; then
    notice "WARNUNG: Signatur von ${latest_tag} abgelaufen oder widerrufen, nicht installiert."
    exit 1
fi

#------------------------------------------------------------------------------
# Wechseln und neu verlinken
#------------------------------------------------------------------------------
previous="${current_tag:-$(git rev-parse --short HEAD)}"
git -c advice.detachedHead=false checkout --quiet "${latest_tag}"
# Ab hier ist der neue, gepruefte Stand aktiv; er darf neue Links anlegen.
"${DOTFILES_DIR}/linux/install.sh" --quiet
notice "Aktualisiert: ${previous} -> ${latest_tag} (signiert von ${signer}). Neue Shell oeffnen."
