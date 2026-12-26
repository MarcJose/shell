# shellcheck shell=bash
# SSH-Server haerten (Konfiguration, Host-Schluessel, Moduli)
#------------------------------------------------------------------------------
if [[ ! -x /usr/sbin/sshd ]]; then
    warn 'openssh-server nicht installiert, SSH-Haertung uebersprungen.'
    return 0
fi

# Port des Servers; anders z. B. mit SSH_PORT=2222.
SSH_PORT="${SSH_PORT:-22}"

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

# Erst pruefen, dann schreiben: Eine ungueltige Datei darf nicht in /etc/ssh
# landen, sonst startet sshd beim naechsten Mal nicht mehr.
sshd_candidate="$(mktemp)"
sed -e "s/@USER@/${SETUP_USER}/" -e "s/@SSH_PORT@/${SSH_PORT}/" \
    "${SETUP_FILES}/ssh/sshd_hardening.conf" > "${sshd_candidate}"
# sshd -t braucht das Verzeichnis; systemd legt es erst mit ssh.service an.
sudo install -d -m 0755 /run/sshd
if ! sudo /usr/sbin/sshd -t -f "${sshd_candidate}"; then
    rm -f "${sshd_candidate}"
    die 'sshd-Vorlage ungueltig (siehe oben), nichts geschrieben.'
fi
write_file /etc/ssh/sshd_config.d/50-hardening.conf < "${sshd_candidate}"
rm -f "${sshd_candidate}"
unset sshd_candidate
# Name der Datei aus dem alten Setup
sudo rm -f /etc/ssh/sshd_config.d/custom.conf

# Diffie-Hellman-Gruppen unter 3072 Bit entfernen.
if awk '$5 < 3071 && $1 !~ /^#/ { found = 1 } END { exit !found }' /etc/ssh/moduli; then
    awk '$1 ~ /^#/ || $5 >= 3071' /etc/ssh/moduli | write_file /etc/ssh/moduli
fi

sudo sshd -t || die 'sshd-Konfiguration ungueltig (siehe oben).'
# Ubuntu startet sshd ueber ssh.socket; laeuft er gerade, neu laden.
sudo systemctl try-reload-or-restart ssh.service 2>/dev/null || true
