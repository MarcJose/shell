# shellcheck shell=bash
#==============================================================================
# Gemeinsame Funktionen fuer die Setup-Module
#==============================================================================
# Jede Funktion ist wiederholbar: Sie aendert nur, was noch nicht stimmt, und
# sagt, was sie getan hat.

# Ausgabe ----------------------------------------------------------------------
log()  { printf '\e[1;34m==>\e[0m %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\e[1;33mWARN:\e[0m %s\n' "$*" >&2; WARNINGS+=("$*"); }
die()  { printf '\e[1;31mFEHLER:\e[0m %s\n' "$*" >&2; exit 1; }

# Ja/Nein-Frage. Mit --yes gilt die Vorgabe (zweites Argument, Standard: nein).
confirm() {
    local question="$1" default="${2:-n}" answer
    if [[ "${ASSUME_YES}" == true ]]; then
        [[ "${default}" == y ]]
        return
    fi
    while true; do
        read -r -p "${question} [y/n]: " answer
        case "${answer}" in
            [YyJj]*) return 0 ;;
            [Nn]*) return 1 ;;
        esac
    done
}

have() { command -v "$1" >/dev/null 2>&1; }

# Laeuft systemd als PID 1? (Unter WSL erst nach systemd=true und Neustart.)
have_systemd() { [[ -d /run/systemd/system ]]; }

# Dateien ----------------------------------------------------------------------
# Datei (aus stdin) nur schreiben, wenn sich der Inhalt aendert. Ziele unter
# $HOME schreibt der Benutzer selbst, alles andere root (ueber sudo).
# FILE_CHANGED sagt danach, ob geschrieben wurde (fuer die Module).
# shellcheck disable=SC2034
#   write_file <ziel> [modus] [besitzer:gruppe]
write_file() {
    local target="$1" mode="${2:-0644}" owner="${3:-}" tmp
    FILE_CHANGED=false
    tmp="$(mktemp)"
    cat > "${tmp}"
    if [[ -f "${target}" ]] && cmp -s "${tmp}" "${target}"; then
        rm -f "${tmp}"
        return 0
    fi
    local cmd=(install -D -m "${mode}")
    [[ -n "${owner}" ]] && cmd+=(-o "${owner%%:*}" -g "${owner##*:}")
    [[ "${target}" == "${HOME}"/* && -z "${owner}" ]] || cmd=(sudo "${cmd[@]}")
    "${cmd[@]}" "${tmp}" "${target}"
    rm -f "${tmp}"
    FILE_CHANGED=true
    info "geschrieben: ${target}"
}

# Wie write_file, aber eine vorhandene Datei bleibt unangetastet (Benutzer-
# Konfigurationen, die man danach selbst pflegt).
write_file_once() {
    local target="$1"
    if [[ -e "${target}" ]]; then
        # shellcheck disable=SC2034  # wird von den Modulen gelesen
        FILE_CHANGED=false
        cat > /dev/null
        info "vorhanden, unveraendert: ${target}"
        return 0
    fi
    write_file "$@"
}

# Datei aus linux/setup/files/ kopieren (siehe write_file / write_file_once).
install_file()      { write_file "$2" "${3:-0644}" "${4:-}" < "${SETUP_FILES}/$1"; }
install_file_once() { write_file_once "$2" "${3:-0644}" "${4:-}" < "${SETUP_FILES}/$1"; }

# Schluessel in einer INI-Datei setzen (Abschnitt anlegen, wenn er fehlt).
# Andere Schluessel und Kommentare bleiben erhalten.
#   ini_set <datei> <abschnitt> <schluessel> <wert>
ini_set() {
    local file="$1" section="$2" key="$3" value="$4" current=''
    [[ -f "${file}" ]] && current="$(cat "${file}")"
    # Leerzeilen am Abschnittsende werden zurueckgehalten, damit ein neuer
    # Schluessel direkt unter den letzten des Abschnitts kommt.
    printf '%s\n' "${current}" | awk -v s="${section}" -v k="${key}" -v v="${value}" '
        function emit() { if (!done) { print k " = " v; done = 1 } }
        function flush() { for (; blanks > 0; blanks--) print "" }
        /^[[:space:]]*$/ { blanks++; next }
        /^[[:space:]]*\[/ {
            if (insec) emit()
            flush()
            insec = ($0 ~ "^[[:space:]]*\\[" s "\\][[:space:]]*$")
            if (insec) seen = 1
            print; next
        }
        insec && $0 ~ "^[[:space:]]*" k "[[:space:]]*=" { flush(); emit(); next }
        { flush(); print }
        END {
            if (insec) emit()
            if (!seen) { print ""; print "[" s "]"; print k " = " v }
        }' | sed '/./,$!d' | write_file "${file}" 0644
}

# Paketquellen und Pakete ------------------------------------------------------
apt_get() {
    sudo DEBIAN_FRONTEND="${DEBIAN_FRONTEND:-noninteractive}" apt-get -y -q \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# Paketquelle im deb822-Format mit eigenem Schluessel anlegen.
#   apt_repo <name> <schluessel-url> <uris> <suites> [components] [architectures]
# Der Schluessel landet unter /etc/apt/keyrings/<name>.asc (ASCII oder binaer,
# beides versteht apt).
apt_repo() {
    local name="$1" key_url="$2" uris="$3" suites="$4" components="${5:-main}" arch="${6:-$(dpkg --print-architecture)}"
    local keyring="/etc/apt/keyrings/${name}.asc" tmp
    tmp="$(mktemp)"
    curl -fsSL --retry 3 "${key_url}" -o "${tmp}" || { rm -f "${tmp}"; die "Schluessel fuer ${name} nicht ladbar: ${key_url}"; }
    if ! cmp -s "${tmp}" "${keyring}" 2>/dev/null; then
        sudo install -D -m 0644 "${tmp}" "${keyring}"
        info "Schluessel: ${keyring}"
    fi
    rm -f "${tmp}"

    {
        printf 'Types: deb\n'
        printf 'URIs: %s\n' "${uris}"
        printf 'Suites: %s\n' "${suites}"
        [[ -n "${components}" ]] && printf 'Components: %s\n' "${components}"
        printf 'Architectures: %s\n' "${arch}"
        printf 'Signed-By: %s\n' "${keyring}"
    } | write_file "/etc/apt/sources.list.d/${name}.sources" 0644

    # Alter Eintrag aus dem frueheren setup.sh im .list-Format
    if [[ -e "/etc/apt/sources.list.d/${name}.list" ]]; then
        sudo rm -f -- "/etc/apt/sources.list.d/${name}.list"
        info "entfernt: /etc/apt/sources.list.d/${name}.list"
    fi
}

# Nur Pakete installieren, die es in den Quellen gibt; fehlende melden statt
# den ganzen Lauf abzubrechen (Namen aendern sich zwischen Releases).
#   apt_install_available <paket>...
apt_install_available() {
    local available missing=() wanted=() pkg
    available="$(apt-cache pkgnames)"
    for pkg in "$@"; do
        if grep -qxF -- "${pkg}" <<< "${available}"; then
            wanted+=("${pkg}")
        else
            missing+=("${pkg}")
        fi
    done
    (( ${#missing[@]} == 0 )) || warn "Nicht in den Paketquellen, uebersprungen: ${missing[*]}"
    (( ${#wanted[@]} == 0 )) || apt_get install "${wanted[@]}"
}

# Paketliste aus linux/setup/packages/<datei> lesen (Kommentare mit #).
read_package_list() {
    sed -e 's/#.*//' -e 's/[[:space:]]\+/\n/g' "${SETUP_DIR}/packages/$1" | sed '/^$/d'
}

# Downloads --------------------------------------------------------------------
# Datei laden und gegen eine SHA256-Summe pruefen.
#   download_verified <url> <ziel> <sha256>
download_verified() {
    local url="$1" target="$2" sha="$3"
    curl -fsSL --retry 3 "${url}" -o "${target}"
    printf '%s  %s\n' "${sha}" "${target}" | sha256sum -c --quiet - \
        || die "Pruefsumme stimmt nicht: ${url}"
}

# Neuestes Release-Tag eines GitHub-Repositories (owner/name).
github_latest_tag() {
    curl -fsSL --retry 3 "https://api.github.com/repos/$1/releases/latest" \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1
}
