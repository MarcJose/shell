# shellcheck shell=bash
# Time zone, sysctl, journald, sudo, login banner, DNS (native only)
#------------------------------------------------------------------------------
TIMEZONE="${TIMEZONE:-Europe/Berlin}"

# timedatectl needs a running systemd, which WSL does not have yet right after the
# change.
if [[ "$(readlink -f /etc/localtime)" != "/usr/share/zoneinfo/${TIMEZONE}" ]]; then
    if have_systemd; then
        sudo timedatectl set-timezone "${TIMEZONE}"
    else
        sudo ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
        printf '%s\n' "${TIMEZONE}" | write_file /etc/timezone
    fi
    info "time zone: ${TIMEZONE}"
fi

# A file of its own instead of overwriting /etc/sysctl.conf.
install_file system/sysctl.conf /etc/sysctl.d/90-dev.conf
sudo sysctl --quiet --load /etc/sysctl.d/90-dev.conf || warn 'The sysctl values take effect after a restart.'
install_file system/journald.conf /etc/systemd/journald.conf.d/00-journal-size.conf

# sudo-rs (default in Ubuntu 26.04) does not know "Defaults insults" and warns on every call.
# Remove the file of the old setup.
if [[ -e /etc/sudoers.d/easteregg ]]; then
    sudo rm -f /etc/sudoers.d/easteregg
    info 'removed: /etc/sudoers.d/easteregg'
fi
# The rights come from the group sudo or wheel; no file for each user is needed.

install_file system/issue /etc/issue
install_file system/issue /etc/issue.net

cron_service=cron.service
[[ "${SETUP_DISTRO}" != arch ]] || cron_service=cronie.service
sudo systemctl enable --now "${cron_service}" sysstat.service >/dev/null 2>&1 \
    || warn 'Cannot enable cron/sysstat (is systemd running?).'
unset cron_service

# DNS: on WSL, WSL itself resolves names (DNS tunneling), and a resolver of our own
# would defeat that. Native: systemd-resolved with DoT.
if [[ "${IS_WSL}" != true ]]; then
    install_file system/resolved.conf /etc/systemd/resolved.conf.d/90-dns-over-tls.conf
    sudo rm -f /etc/systemd/resolved.conf.d/custom.conf
    sudo systemctl try-restart systemd-resolved.service || true
fi
