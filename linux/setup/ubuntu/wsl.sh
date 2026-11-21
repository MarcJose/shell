# shellcheck shell=bash
# WSL: /etc/wsl.conf (systemd, Laufwerke, Interop, Standardbenutzer)
#------------------------------------------------------------------------------
if [[ "${IS_WSL}" != true ]]; then
    info 'Kein WSL, uebersprungen.'
    return 0
fi

# Nur einzelne Schluessel setzen: Das Ubuntu-Image bringt eine wsl.conf mit,
# deren uebrige Eintraege bleiben sollen.
ini_set /etc/wsl.conf boot systemd true
ini_set /etc/wsl.conf automount enabled true
ini_set /etc/wsl.conf automount options '"metadata,umask=22,fmask=11"'
ini_set /etc/wsl.conf automount mountFsTab true
ini_set /etc/wsl.conf interop enabled true
# Windows-PATH nicht anhaengen: schnellere Completion, keine .exe-Verwechslung.
ini_set /etc/wsl.conf interop appendWindowsPath false
ini_set /etc/wsl.conf user default "${SETUP_USER}"
# WSL erzeugt resolv.conf selbst (DNS-Tunneling, VPN-tauglich).
ini_set /etc/wsl.conf network generateResolvConf true

# Das alte Setup hat resolv.conf mit festen Servern geschrieben und per
# chattr +i gesperrt. Entsperren; WSL ersetzt die Datei beim naechsten Start.
for f in /etc/resolv.conf /etc/resolv.conf.head; do
    if [[ -e "${f}" && ! -L "${f}" ]] && lsattr -d "${f}" 2>/dev/null | awk '{exit !($1 ~ /i/)}'; then
        sudo chattr -i "${f}"
        info "entsperrt: ${f}"
    fi
done
sudo rm -f /etc/resolv.conf.head /etc/systemd/resolved.conf.d/custom.conf
unset f

info 'Fuer Windows-Seite (.wslconfig) siehe README: networkingMode=mirrored, dnsTunneling=true.'
