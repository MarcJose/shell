# shellcheck shell=bash
# Harden the SSH server (configuration, host keys, moduli)
#------------------------------------------------------------------------------
if [[ ! -x /usr/sbin/sshd ]]; then
    warn 'The SSH server is not installed, SSH hardening skipped.'
    return 0
fi

# Port of the server; another one with SSH_PORT=2222, for example.
SSH_PORT="${SSH_PORT:-22}"
# Networks that may log in, such as SSH_ALLOW_FROM=192.168.0.0/16,127.0.0.1; without it, all.
ssh_allow_users="${SETUP_USER}"
if [[ -n "${SSH_ALLOW_FROM:-}" ]]; then
    ssh_allow_users="${SETUP_USER}@${SSH_ALLOW_FROM//,/ ${SETUP_USER}@}"
fi

# Create host keys only if they are missing, RSA is shorter than 4096 bits or ECDSA
# than 521; otherwise the fingerprints change on every run and all clients warn.
if [[ ! -f /etc/ssh/ssh_host_ed25519_key ]]; then
    sudo ssh-keygen -q -t ed25519 -a 100 -f /etc/ssh/ssh_host_ed25519_key -N '' -C ''
    info 'new host key: ed25519'
fi
# The package of Ubuntu creates one with 256 bits, which HostKeyAlgorithms does not allow.
ecdsa_bits="$(sudo ssh-keygen -l -f /etc/ssh/ssh_host_ecdsa_key 2>/dev/null | awk '{print $1}' || true)"
if [[ -z "${ecdsa_bits}" || "${ecdsa_bits}" -lt 521 ]]; then
    sudo rm -f /etc/ssh/ssh_host_ecdsa_key /etc/ssh/ssh_host_ecdsa_key.pub
    sudo ssh-keygen -q -t ecdsa -b 521 -a 100 -f /etc/ssh/ssh_host_ecdsa_key -N '' -C ''
    info 'new host key: ECDSA 521'
fi
unset ecdsa_bits
if [[ ! -f /etc/ssh/ssh_host_mldsa44_ed25519_key ]] && ssh -Q key | grep -xF ssh-mldsa44-ed25519 >/dev/null; then
    sudo ssh-keygen -q -t mldsa44-ed25519 -a 100 -f /etc/ssh/ssh_host_mldsa44_ed25519_key -N '' -C ''
    info 'new host key of type ML-DSA'
fi
rsa_bits="$(sudo ssh-keygen -l -f /etc/ssh/ssh_host_rsa_key 2>/dev/null | awk '{print $1}' || true)"
if [[ -z "${rsa_bits}" || "${rsa_bits}" -lt 4096 ]]; then
    sudo rm -f /etc/ssh/ssh_host_rsa_key /etc/ssh/ssh_host_rsa_key.pub
    sudo ssh-keygen -q -t rsa -b 4096 -a 100 -f /etc/ssh/ssh_host_rsa_key -N '' -C ''
    info 'new host key: RSA 4096'
fi
unset rsa_bits

# Check first, then write: an invalid file must not get into /etc/ssh, or sshd does not
# start the next time.
sshd_candidate="$(mktemp)"
sed -e "s/@USER@/${SETUP_USER}/" -e "s#@ALLOW_USERS@#${ssh_allow_users}#" -e "s/@SSH_PORT@/${SSH_PORT}/" \
    "${SETUP_FILES}/ssh/sshd_hardening.conf" | ssh_known_algorithms > "${sshd_candidate}"
unset ssh_allow_users
[[ -f /etc/ssh/ssh_host_mldsa44_ed25519_key ]] || sed -i '/^HostKey .*mldsa44/d' "${sshd_candidate}"
# Only sshd of Debian and Ubuntu knows this option.
[[ "${SETUP_DISTRO}" == ubuntu ]] || sed -i '/^DebianBanner /d' "${sshd_candidate}"
# sshd -t needs the directory; systemd creates it only with ssh.service.
sudo install -d -m 0755 /run/sshd
if ! sudo /usr/sbin/sshd -t -f "${sshd_candidate}"; then
    rm -f "${sshd_candidate}"
    die 'Invalid sshd template (see above), nothing written.'
fi
# sshd takes the first value it reads, so this has to come before files such as 50-cloud-init.conf,
# which turns on passwords.
write_file /etc/ssh/sshd_config.d/10-hardening.conf < "${sshd_candidate}"
rm -f "${sshd_candidate}"
unset sshd_candidate
# File names of older versions
sudo rm -f /etc/ssh/sshd_config.d/custom.conf /etc/ssh/sshd_config.d/50-hardening.conf

# Remove Diffie-Hellman groups below 3072 bits.
if awk '$5 < 3071 && $1 !~ /^#/ { found = 1 } END { exit !found }' /etc/ssh/moduli; then
    awk '$1 ~ /^#/ || $5 >= 3071' /etc/ssh/moduli | write_file /etc/ssh/moduli
fi

sudo sshd -t || die 'Invalid sshd configuration (see above).'
# Ubuntu starts sshd through ssh.socket; reload it if it is running. On Arch, sshd stays off
# until somebody turns it on: systemctl enable --now sshd
sudo systemctl try-reload-or-restart "$([[ "${SETUP_DISTRO}" == arch ]] && echo sshd || echo ssh).service" 2>/dev/null || true
