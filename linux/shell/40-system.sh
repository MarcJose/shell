# shellcheck shell=bash
#==============================================================================
# System-, Medien- und Update-Funktionen
#==============================================================================

#------------------------------------------------------------------------------
# Systeminfo und Begruessung
#------------------------------------------------------------------------------
# Liest nur lokale Quellen (kein Netzwerk) und fragt erst beim Aufruf ab.
__sysinfo() {
    local os='' cpu cores gpu ram_kb ip mac iface
    [ -r /etc/os-release ] && os=$(sed -n 's/^PRETTY_NAME="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /etc/os-release)
    cpu=$(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | sort -u | head -1)
    cores=$(grep -c '^processor' /proc/cpuinfo)
    if command -v lspci >/dev/null 2>&1; then
        gpu=$(lspci | sed -n 's/^.*\(VGA compatible controller\|3D controller\|Display controller\): //p' | paste -sd ';' - | sed 's/;/; /g')
    fi
    ram_kb=$(sed -n 's/^MemTotal: *\([0-9]*\) kB$/\1/p' /proc/meminfo)
    iface=$(ip -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p')
    if [ -n "${iface}" ]; then
        ip=$(ip -o -4 addr show dev "${iface}" | awk '{print $4}' | head -1)
        mac=$(cat "/sys/class/net/${iface}/address" 2>/dev/null)
    fi
    printf 'System Information:\n'
    printf ' OS:     %s\n' "${os:-unknown}"
    printf ' Kernel: %s\n' "$(uname -r)"
    printf ' CPU:    %s (%s threads)\n' "${cpu:-unknown}" "${cores}"
    printf ' GPU:    %s\n' "${gpu:-unknown}"
    printf ' RAM:    %s GiB\n' "$(( ${ram_kb:-0} / 1024 / 1024 ))"
    printf ' IP:     %s (%s)\n' "${ip:-offline}" "${iface:-none}"
    printf ' MAC:    %s' "${mac:-n/a}"
}

__welcome() {
    if command -v cowthink >/dev/null 2>&1; then
        __sysinfo | cowthink -W 500 -n
    else
        __sysinfo
        echo
    fi
}

#------------------------------------------------------------------------------
# Kleine Helfer
#------------------------------------------------------------------------------
# Letzten Befehl mit sudo wiederholen (ersetzt den Alias "sudo !!", der in
# Aliasen nicht funktioniert).
please() {
    local last
    last=$(fc -ln -1) || return
    echo "sudo ${last}"
    eval "sudo ${last}"
}

# Zufallszeichenkette, Standardlaenge 64.
random() {
    LC_ALL=C tr -dc '_A-Za-z0-9-' </dev/urandom | head -c "${1:-64}"
    echo
}

# Datei(en) per rsync auf einen anderen Rechner kopieren.
ssh_copy() {
    local host="${1:-}" port="${2:-}" user="${3:-}" source="${4:-}" target="${5:-}"
    if [ -z "${host}" ] || [ -z "${port}" ] || [ -z "${user}" ] || [ -z "${source}" ] || [ -z "${target}" ]; then
        __error 'Please call as ssh_copy HOST PORT USER SOURCE TARGET'
        return 1
    fi
    if [ ! -e "${source}" ]; then
        __error "Source file(s) not found at: ${source}"
        return 1
    fi
    rsync -vcrlptgoDHEAXh --delete --progress --stats \
        --rsh="ssh -p ${port}" "${source}" "${user}@${host}:${target}"
}

# GPG-Schluessel auf mehrere Keyserver laden.
__gpg_upload() {
    local fingerprint="${1:-}" server
    if [ -z "${fingerprint}" ]; then
        __error 'Usage: gpg-publish <fingerprint>'
        return 1
    fi
    for server in hkps://keyserver.ubuntu.com hkps://pgpkeys.eu; do
        gpg --keyserver "${server}" --send-keys "${fingerprint}"
    done
    # keys.openpgp.org will den Schluessel per HTTP und verschickt eine Bestaetigungsmail.
    gpg --export "${fingerprint}" | curl -fsS -T - https://keys.openpgp.org
}

# fail2ban: Status und gebannte IPs je Jail.
fail2banLog() {
    if ! systemctl is-active --quiet fail2ban; then
        echo 'Status: inactive'
        return 1
    fi
    echo 'Status: running'

    local jail status count
    for jail in $(sudo fail2ban-client status | sed -n 's/^.*Jail list:[[:space:]]*//p' | tr ',' ' '); do
        status=$(sudo fail2ban-client status "${jail}")
        count=$(printf '%s\n' "${status}" | sed -n 's/^.*Currently banned:[[:space:]]*//p')
        printf '\n%s: %s banned IPs\n' "${jail}" "${count:-0}"
        if [ "${count:-0}" -gt 0 ]; then
            printf '%s\n' "${status}" | sed -n 's/^.*Banned IP list:[[:space:]]*//p'
        fi
    done
}

#------------------------------------------------------------------------------
# Medien
#------------------------------------------------------------------------------
# Video auf Zielgroesse komprimieren (2 Durchlaeufe, x264, max. 24 fps).
compress_video() {
    if [ "$#" -ne 3 ]; then
        echo 'Usage: compress_video <file> <width> <target_size_mb>'
        return 1
    fi
    local input="$1" width="$2" target_mb="$3"
    if [ ! -f "${input}" ]; then
        __error 'Input file not found'
        return 1
    fi

    local output="${input%.*}_compressed.${input##*.}"
    local passlog
    passlog=$(mktemp -d) || return

    echo '→ Probing media'
    local duration_raw duration orig_fps target_fps orig_audio_br audio_bitrate total_bitrate video_bitrate
    duration_raw=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "${input}")
    duration=$(printf '%.0f' "${duration_raw:-0}")
    if [ "${duration}" -le 0 ]; then
        __error 'Unable to determine duration'
        rm -rf "${passlog}"
        return 1
    fi

    orig_fps=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate \
        -of default=noprint_wrappers=1:nokey=1 "${input}")
    target_fps=$(awk -v fps="${orig_fps}" 'BEGIN { split(fps, a, "/"); f = (a[2] == "" ? a[1] : a[1] / a[2]); if (f < 24) printf "%.3f", f; else print 24 }')

    orig_audio_br=$(ffprobe -v error -select_streams a:0 -show_entries stream=bit_rate \
        -of default=noprint_wrappers=1:nokey=1 "${input}")
    case "${orig_audio_br}" in
        ''|*[!0-9]*) orig_audio_br=48000 ;;
    esac
    audio_bitrate=$(( orig_audio_br / 1000 ))
    [ "${audio_bitrate}" -gt 48 ] && audio_bitrate=48

    total_bitrate=$(( target_mb * 8192 / duration ))
    video_bitrate=$(( total_bitrate - audio_bitrate ))
    if [ "${video_bitrate}" -le 0 ]; then
        __error 'Target size too small for this duration'
        rm -rf "${passlog}"
        return 1
    fi

    echo "→ Target width:       ${width}px (aspect preserved)"
    echo "→ Target FPS:         ${target_fps}"
    echo "→ Video bitrate:      ${video_bitrate} kbps"
    echo "→ Audio bitrate:      ${audio_bitrate} kbps"
    echo "→ Output:             ${output}"

    local result=0
    ffmpeg -hide_banner -loglevel warning -y -i "${input}" -vf "scale=${width}:-2" -r "${target_fps}" \
        -c:v libx264 -b:v "${video_bitrate}k" -pass 1 -passlogfile "${passlog}/pass" -an -f null /dev/null \
    && ffmpeg -hide_banner -loglevel warning -y -i "${input}" -vf "scale=${width}:-2" -r "${target_fps}" \
        -c:v libx264 -b:v "${video_bitrate}k" -pass 2 -passlogfile "${passlog}/pass" \
        -c:a aac -b:a "${audio_bitrate}k" "${output}" \
    || result=$?
    rm -rf "${passlog}"

    if [ "${result}" -eq 0 ]; then
        echo '✓ Compression complete'
    else
        __error 'Failed to convert'
        return "${result}"
    fi
}

#------------------------------------------------------------------------------
# Werkzeuge aktualisieren
#------------------------------------------------------------------------------
# nvm, Node (LTS und aktuell) und npm aktualisieren, alte Versionen entfernen.
update_node() {
    echo 'Updating nvm...'
    # Neuestes Release-Tag statt master, wie es nvm selbst empfiehlt.
    local nvm_version
    nvm_version=$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p')
    if [ -z "${nvm_version}" ]; then
        __error 'Could not determine latest nvm version'
        return 1
    fi
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_version}/install.sh" \
        | PROFILE=/dev/null NVM_DIR="${NVM_DIR}" bash >/dev/null || return
    # shellcheck disable=SC1091
    . "${NVM_DIR}/nvm.sh" >/dev/null || return

    echo 'Installing latest LTS version...'
    nvm install --lts >/dev/null && nvm install-latest-npm >/dev/null || return
    local latest_lts latest_stable version
    latest_lts=$(nvm current)

    echo 'Installing latest stable version...'
    nvm install node >/dev/null && nvm install-latest-npm >/dev/null || return
    latest_stable=$(nvm current)

    echo "Setting default Node.js version to LTS: ${latest_lts}"
    nvm alias default "${latest_lts}" >/dev/null

    echo 'Cleaning up old versions...'
    while IFS= read -r version; do
        if [ "${version}" != "${latest_lts}" ] && [ "${version}" != "${latest_stable}" ]; then
            echo "Removing version ${version}"
            nvm uninstall "${version}"
        fi
    done < <(nvm ls --no-colors --no-alias | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' | sort -u)

    nvm use --silent --lts
    echo 'Update complete!'
    echo "LTS version (default): ${latest_lts}"
    echo "Latest stable version: ${latest_stable}"
    echo "Current Node version: $(node -v)"
}

# GitHub CLI aus dem neuesten Release nach /usr/local/bin installieren.
# Unter Arch besser das Paket github-cli nehmen.
update_ghcli() {
    local version arch tmp
    case "$(uname -m)" in
        x86_64) arch=amd64 ;;
        aarch64) arch=arm64 ;;
        *) __error "Unsupported architecture: $(uname -m)"; return 1 ;;
    esac
    version=$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')
    if [ -z "${version}" ]; then
        __error 'Could not determine latest gh version'
        return 1
    fi
    tmp=$(mktemp -d) || return
    (
        cd "${tmp}" || exit 1
        curl -fsSLO "https://github.com/cli/cli/releases/download/v${version}/gh_${version}_linux_${arch}.tar.gz" \
        && curl -fsSLO "https://github.com/cli/cli/releases/download/v${version}/gh_${version}_checksums.txt" \
        && grep " gh_${version}_linux_${arch}.tar.gz\$" "gh_${version}_checksums.txt" | sha256sum -c - \
        && tar -xzf "gh_${version}_linux_${arch}.tar.gz" \
        && sudo install -m 0755 "gh_${version}_linux_${arch}/bin/gh" /usr/local/bin/gh
    )
    local result=$?
    rm -rf "${tmp}"
    [ "${result}" -eq 0 ] || return "${result}"
    hash -r
    gh --version
}
