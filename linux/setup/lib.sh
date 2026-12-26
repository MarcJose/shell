# shellcheck shell=bash
#==============================================================================
# Shared functions of the setup modules
#==============================================================================
# Every function can run again: it changes only what is not right yet, and says what
# it did.

# Output -----------------------------------------------------------------------
log()  { printf '\e[1;34m==>\e[0m %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\e[1;33mWARN:\e[0m %s\n' "$*" >&2; WARNINGS+=("$*"); }
die()  { printf '\e[1;31mERROR:\e[0m %s\n' "$*" >&2; exit 1; }

# Yes/no question. With --yes the default counts (second argument, else no).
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

# Does systemd run as PID 1? (On WSL only after systemd=true and a restart.)
have_systemd() { [[ -d /run/systemd/system ]]; }

# Switch a fresh clone to the newest signed release; only then it gets updates. A clone that
# somebody works in stays as it is: another branch, changes, or commits of its own.
use_release() {
    local -a git=(git -C "${DOTFILES_DIR}")
    [[ "$("${git[@]}" symbolic-ref -q --short HEAD)" == main ]] || return 0
    [[ -z "$("${git[@]}" status --porcelain)" ]] || return 0
    "${git[@]}" merge-base --is-ancestor HEAD refs/remotes/origin/main 2>/dev/null || return 0
    if ! confirm 'Switch to the newest signed release, which updates itself?' y; then
        info 'No automatic updates. Turn them on with: linux/install.sh --release'
        return 0
    fi
    "${DOTFILES_DIR}/linux/install.sh" --release \
        || warn 'Not switched to a signed release, no automatic updates. Try again with: linux/install.sh --release'
}

# Files ------------------------------------------------------------------------
# Write a file (from stdin) only if its content changes. The user writes targets below
# $HOME, root writes everything else (through sudo). FILE_CHANGED then tells the
# modules whether it was written.
# shellcheck disable=SC2034
#   write_file <target> [mode] [owner:group]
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
    info "written: ${target}"
}

# Like write_file, but an existing file stays as it is (user configuration that is
# maintained by hand from then on).
write_file_once() {
    local target="$1"
    if [[ -e "${target}" ]]; then
        # shellcheck disable=SC2034  # read by the modules
        FILE_CHANGED=false
        cat > /dev/null
        info "exists, unchanged: ${target}"
        return 0
    fi
    write_file "$@"
}

# Copy a file from linux/setup/files/ (see write_file and write_file_once).
install_file()      { write_file "$2" "${3:-0644}" "${4:-}" < "${SETUP_FILES}/$1"; }
install_file_once() { write_file_once "$2" "${3:-0644}" "${4:-}" < "${SETUP_FILES}/$1"; }

# Set a key in an INI file (the section is added if it is missing). Other keys and
# comments stay.
#   ini_set <file> <section> <key> <value>
ini_set() {
    local file="$1" section="$2" key="$3" value="$4" current=''
    [[ -f "${file}" ]] && current="$(cat "${file}")"
    # Blank lines at the end of a section are held back, so that a new key comes right
    # below the last one of the section.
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

# Package sources and packages -------------------------------------------------
apt_get() {
    sudo DEBIAN_FRONTEND="${DEBIAN_FRONTEND:-noninteractive}" apt-get -y -q \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# Add a package source in the deb822 format with a key of its own.
#   apt_repo <name> <key-url> <uris> <suites> [components] [architectures]
# The key goes to /etc/apt/keyrings/<name>.asc (ASCII or binary, apt reads both).
apt_repo() {
    local name="$1" key_url="$2" uris="$3" suites="$4" components="${5-main}" arch="${6:-$(dpkg --print-architecture)}"
    local keyring="/etc/apt/keyrings/${name}.asc" tmp
    tmp="$(mktemp)"
    curl -fsSL --retry 3 "${key_url}" -o "${tmp}" || { rm -f "${tmp}"; die "Cannot download the key of ${name}: ${key_url}"; }
    if ! cmp -s "${tmp}" "${keyring}" 2>/dev/null; then
        sudo install -D -m 0644 "${tmp}" "${keyring}"
        info "key: ${keyring}"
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

    # Old entry in the .list format from the former setup.sh
    if [[ -e "/etc/apt/sources.list.d/${name}.list" ]]; then
        sudo rm -f -- "/etc/apt/sources.list.d/${name}.list"
        info "removed: /etc/apt/sources.list.d/${name}.list"
    fi
}

# Install only packages that the sources have, and report missing ones instead of
# stopping the whole run (names change between releases).
#   apt_install_available <package>...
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
    (( ${#missing[@]} == 0 )) || warn "Not in the package sources, skipped: ${missing[*]}"
    (( ${#wanted[@]} == 0 )) || apt_get install "${wanted[@]}"
}

# Read a package list from linux/setup/packages/<file> (comments with #).
read_package_list() {
    sed -e 's/#.*//' -e 's/[[:space:]]\+/\n/g' "${SETUP_DIR}/packages/$1" | sed '/^$/d'
}

# Downloads --------------------------------------------------------------------
# Download a file and check it against a SHA256 checksum.
#   download_verified <url> <target> <sha256>
download_verified() {
    local url="$1" target="$2" sha="$3"
    curl -fsSL --retry 3 "${url}" -o "${target}"
    printf '%s  %s\n' "${sha}" "${target}" | sha256sum -c --quiet - \
        || die "Wrong checksum: ${url}"
}

# Newest release tag of a GitHub repository (owner/name).
github_latest_tag() {
    curl -fsSL --retry 3 "https://api.github.com/repos/$1/releases/latest" \
        | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1
}
