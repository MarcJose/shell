# shellcheck shell=bash
# Zeitzone, sysctl, journald, sudo, Anmeldebanner, DNS (nur nativ)
#------------------------------------------------------------------------------
TIMEZONE="${TIMEZONE:-Europe/Berlin}"

# timedatectl braucht ein laufendes systemd; direkt nach der Umstellung unter
# WSL laeuft es noch nicht.
if [[ "$(readlink -f /etc/localtime)" != "/usr/share/zoneinfo/${TIMEZONE}" ]]; then
    if have_systemd; then
        sudo timedatectl set-timezone "${TIMEZONE}"
    else
        sudo ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
        printf '%s\n' "${TIMEZONE}" | write_file /etc/timezone
    fi
    info "Zeitzone: ${TIMEZONE}"
fi

# Eigene Datei statt /etc/sysctl.conf zu ueberschreiben.
install_file system/sysctl.conf /etc/sysctl.d/90-dev.conf
sudo sysctl --quiet --load /etc/sysctl.d/90-dev.conf || warn 'sysctl-Werte erst nach Neustart aktiv.'
install_file system/journald.conf /etc/systemd/journald.conf.d/00-journal-size.conf

# sudo-rs (Standard in 26.04) kennt "Defaults insults" nicht und warnt bei
# jedem Aufruf. Die Datei aus dem alten Setup entfernen.
if [[ -e /etc/sudoers.d/easteregg ]]; then
    sudo rm -f /etc/sudoers.d/easteregg
    info 'entfernt: /etc/sudoers.d/easteregg'
fi
# Rechte kommen ueber die Gruppe sudo (Modul user); eine eigene Datei je
# Benutzer ist nicht noetig.

install_file system/issue /etc/issue
install_file system/issue /etc/issue.net

sudo systemctl enable --now cron.service sysstat.service >/dev/null 2>&1 \
    || warn 'cron/sysstat nicht aktivierbar (laeuft systemd?).'

# DNS: Unter WSL liefert WSL selbst die Namensaufloesung (DNS-Tunneling),
# ein eigener Resolver wuerde sie aushebeln. Nativ: systemd-resolved mit DoT.
if [[ "${IS_WSL}" != true ]]; then
    install_file system/resolved.conf /etc/systemd/resolved.conf.d/90-dns-over-tls.conf
    sudo rm -f /etc/systemd/resolved.conf.d/custom.conf
    sudo systemctl try-restart systemd-resolved.service || true
fi
