# shellcheck shell=bash
# SSH-Server haerten (Konfiguration, Host-Schluessel, Moduli)
#------------------------------------------------------------------------------
if [[ ! -x /usr/sbin/sshd ]]; then
    warn 'openssh-server nicht installiert, SSH-Haertung uebersprungen.'
    return 0
fi

sed "s/@USER@/${SETUP_USER}/" "${SETUP_FILES}/ssh/sshd_hardening.conf" \
    | write_file /etc/ssh/sshd_config.d/50-hardening.conf
# Name der Datei aus dem alten Setup
sudo rm -f /etc/ssh/sshd_config.d/custom.conf

# Host-Schluessel nur erzeugen, wenn sie fehlen oder RSA zu kurz ist; sonst
# aendern sich bei jedem Lauf die Fingerprints und alle Clients warnen.
if [[ ! -f /etc/ssh/ssh_host_ed25519_key ]]; then
    sudo ssh-keygen -q -t ed25519 -a 100 -f /etc/ssh/ssh_host_ed25519_key -N '' -C ''
    info 'neuer Host-Schluessel: ed25519'
fi
rsa_bits="$(sudo ssh-keygen -l -f /etc/ssh/ssh_host_rsa_key 2>/dev/null | awk '{print $1}' || true)"
if [[ -z "${rsa_bits}" || "${rsa_bits}" -lt 3072 ]]; then
    sudo rm -f /etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_rsa_key.pub
    sudo ssh-keygen -q -t rsa -b 4096 -a 100 -f /etc/ssh/ssh_host_rsa_key -N '' -C ''
    info 'neuer Host-Schluessel: RSA 4096'
fi
unset rsa_bits

# Diffie-Hellman-Gruppen unter 3072 Bit entfernen.
if awk '$5 < 3071 && $1 !~ /^#/ { found = 1 } END { exit !found }' /etc/ssh/moduli; then
    awk '$1 ~ /^#/ || $5 >= 3071' /etc/ssh/moduli | write_file /etc/ssh/moduli
fi

sudo sshd -t || die 'sshd-Konfiguration ungueltig (siehe oben).'
# Ubuntu startet sshd ueber ssh.socket; laeuft er gerade, neu laden.
sudo systemctl try-reload-or-restart ssh.service 2>/dev/null || true
