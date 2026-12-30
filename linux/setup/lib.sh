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

# SSH --------------------------------------------------------------------------
# Leave out the algorithms that ssh of this system does not know; with one of them, neither ssh nor
# sshd would start. Reads a configuration from stdin.
ssh_known_algorithms() {
    { for kind in cipher mac kex key key-sig; do ssh -Q "${kind}"; done; echo; cat; } | awk '
        !config { if ($0 == "") config = 1; else known[$0] = 1; next }
        $1 ~ /^(Ciphers|MACs|[A-Za-z]+Algorithms)$/ {
            n = split($2, names, ","); list = ""
            for (i = 1; i <= n; i++) if (names[i] in known) list = list (list == "" ? "" : ",") names[i]
            sub(/[^[:space:]]+[[:space:]]*$/, list)
        }
        { print }'
}

# PHP --------------------------------------------------------------------------
# Leave out the extensions that the given files turn on already; PHP warns about each one that
# it loads twice. Reads an ini file from stdin.
php_missing_extensions() {
    awk '
        /^[[:space:]]*extension[[:space:]]*=/ {
            name = $0
            sub(/^[^=]*=[[:space:]]*/, "", name); sub(/[[:space:]]*(;.*)?$/, "", name)
            gsub(/"|^.*\/|\.so/, "", name)
            if (FILENAME != "-") known[name] = 1
            else if (name in known) next
        }
        FILENAME == "-" { print }' "$@" -
}

# Package sources and packages -------------------------------------------------
apt_get() {
    sudo DEBIAN_FRONTEND="${DEBIAN_FRONTEND:-noninteractive}" apt-get -y -q \
        -o Acquire::Retries=3 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "$@"
}

# Add a package source in the deb822 format with a key of its own.
#   apt_repo <name> <key-url> <uris> <suites> [components] [architectures]
# The key goes to /etc/apt/keyrings/<name>.asc, or .gpg if it is binary: apt goes by the name. If it cannot be
# downloaded, a source that is already there stays, and a new one is left out.
apt_repo() {
    local name="$1" key_url="$2" uris="$3" suites="$4" components="${5-main}" arch="${6:-$(dpkg --print-architecture)}"
    local keyring="/etc/apt/keyrings/${name}.asc" tmp
    tmp="$(mktemp)"
    curl -fsSL --retry 3 "${key_url}" -o "${tmp}" || {
        rm -f "${tmp}"
        warn "Cannot download the key of ${name}, source not updated: ${key_url}"
        return 0
    }
    grep -q '^-----BEGIN PGP' "${tmp}" || keyring="${keyring%.asc}.gpg"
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

# The same for packages of vendors: one that cannot be downloaded is reported and does not stop
# the run, nor the other packages.
apt_install_vendor() {
    local pkg
    for pkg in "$@"; do
        apt_install_available "${pkg}" || warn "Not installed: ${pkg}. Run the setup again later."
    done
}

# Like apt_install_available, for Arch.
pacman_install_available() {
    local available missing=() wanted=() pkg
    available="$(pacman -Slq)"
    for pkg in "$@"; do
        if grep -qxF -- "${pkg}" <<< "${available}"; then
            wanted+=("${pkg}")
        else
            missing+=("${pkg}")
        fi
    done
    (( ${#missing[@]} == 0 )) || warn "Not in the package sources, skipped: ${missing[*]}"
    # Leave out what is there already, maybe from another package such as yt-dlp-git: pacman would
    # ask whether to replace it, and stop the setup.
    (( ${#wanted[@]} == 0 )) || mapfile -t wanted < <(pacman -T "${wanted[@]}" || true)
    (( ${#wanted[@]} == 0 )) || sudo pacman -S --needed --noconfirm "${wanted[@]}"
}

# Build yay, which installs packages from the AUR and updates them.
install_yay() {
    local yay_dir
    yay_dir="$(mktemp -d)"
    if git clone --quiet --depth 1 https://aur.archlinux.org/yay-bin.git "${yay_dir}/yay-bin" \
        && (cd "${yay_dir}/yay-bin" && makepkg --syncdeps --install --noconfirm); then
        info 'yay installed.'
    fi
    rm -rf -- "${yay_dir}"
}

# Install packages from the AUR with yay, one by one; one that fails is reported.
aur_install() {
    local pkg
    have yay || install_yay
    if ! have yay; then
        warn "Not installed, as yay is missing: $*"
        return 0
    fi
    for pkg in "$@"; do
        # Also if another package has it, such as nuclei-git for nuclei-bin.
        pacman -Q "${pkg}" >/dev/null 2>&1 || pacman -T "${pkg%-bin}" >/dev/null && continue
        yay -S --needed --noconfirm --removemake --mflags --nocheck "${pkg}" \
            || warn "Not installed: ${pkg} (AUR). Run the setup again later."
    done
}

# Keep updatedb of plocate away from the drives of Windows, which WSL mounts as 9p: it would read
# all of C: for many minutes. The Ubuntu package runs updatedb while it is installed, so this has
# to happen before; the template is its own file with 9p.
exclude_windows_drives() {
    local conf="${1:-/etc/updatedb.conf}"
    if [[ ! -e "${conf}" ]]; then
        install_file system/updatedb.conf "${conf}"
    elif ! grep -qE '^PRUNEFS.*[" ]9p[" ]' "${conf}"; then
        sed -E 's/^(PRUNEFS *= *")/\19p /' "${conf}" | write_file "${conf}"
    fi
}

# Read a package list from linux/setup/packages/<file> (comments with #).
read_package_list() {
    sed -e 's/#.*//' -e 's/[[:space:]]\+/\n/g' "${SETUP_DIR}/packages/$1" | sed '/^$/d'
}

# Downloads --------------------------------------------------------------------
# Download a file and check it against a SHA256 checksum.
# Fails if the download does; a wrong checksum stops the setup.
#   download_verified <url> <target> <sha256>
download_verified() {
    local url="$1" target="$2" sha="$3"
    curl -fsSL --retry 3 "${url}" -o "${target}" || return 1
    printf '%s  %s\n' "${sha}" "${target}" | sha256sum -c --quiet - \
        || die "Wrong checksum: ${url}"
}

# Newest release tag of a GitHub repository (owner/name).
github_latest_tag() {
    # Not through the API, which allows only 60 requests an hour.
    # -L: a project that has moved redirects twice.
    curl -fsSIL --retry 3 "https://github.com/$1/releases/latest" | tr -d '\r' \
        | sed -n 's#^[Ll]ocation: .*/releases/tag/##p' | head -n 1
}

# Whether a program is in this version; they do not agree on how to ask for it.
program_has_version() {
    local option
    for option in --version version -V; do
        [[ "$(timeout 20 "$1" "${option}" 2>&1 </dev/null || true)" != *"$2"* ]] || return 0
    done
    return 1
}

# Install a program from the newest release on GitHub, unless it is there in this version.
#   release_binary <owner/name> <program> <file> [folder]
# <file> is a .tar.gz or .zip with the program in it, or the program itself; @V@ stands for the
# version.
release_binary() {
    local repo="$1" program="$2" folder="${4:-/usr/local/bin}" file tag tmp found
    local -a cmd=(install -D -m 0755)
    [[ "${folder}" == "${HOME}"/* ]] || cmd=(sudo "${cmd[@]}")
    tag="$(github_latest_tag "${repo}" || true)"
    if [[ -z "${tag}" ]]; then
        warn "${program}: cannot find out the newest version, skipped."
        return 0
    fi
    if [[ -x "${folder}/${program}" ]] && program_has_version "${folder}/${program}" "${tag#v}"; then
        info "${program} ${tag#v} is up to date."
        return 0
    fi
    file="${3//@V@/${tag#v}}"
    tmp="$(mktemp -d)"
    if github_download "${repo}" "${tag}" "${file}" "${tmp}/archive" && mkdir "${tmp}/files" \
        && case "${file}" in
            *.tar.gz) tar -xzf "${tmp}/archive" -C "${tmp}/files" ;;
            *.zip) unzip -q "${tmp}/archive" -d "${tmp}/files" ;;
            *) cp "${tmp}/archive" "${tmp}/files/${program}" ;;
        esac && found="$(find "${tmp}/files" -type f -name "${program}" -print -quit)" && [[ -n "${found}" ]]; then
        "${cmd[@]}" "${found}" "${folder}/${program}"
        info "${program} ${tag#v} installed."
    else
        warn "${program}: cannot download it, skipped."
    fi
    rm -rf -- "${tmp}"
}

# Download a file of a GitHub release and check it against the SHA256 that GitHub names.
#   github_download <owner/name> <tag> <file> <target>
github_download() {
    local sha
    sha="$(curl -fsSL --retry 3 "https://api.github.com/repos/$1/releases/tags/$2" \
        | jq -r --arg file "$3" '.assets[] | select(.name == $file) | .digest // "" | ltrimstr("sha256:")')" || return 1
    [[ -n "${sha}" ]] || return 1
    download_verified "https://github.com/$1/releases/download/$2/$3" "$4" "${sha}"
}
