# shellcheck shell=bash
# Configuration, service and group of Docker; the docker modules source this
#------------------------------------------------------------------------------
# Address pools for container networks: 10.200.0.0/16 instead of 192.168.0.0/16, which
# collides with most home networks. No proxy, and iptables stays on, as containers
# have no NAT otherwise.
write_file /etc/docker/daemon.json <<'JSON'
{
  "default-address-pools": [
    { "base": "10.200.0.0/16", "size": 24 }
  ]
}
JSON

# Remove the symlink of the old setup (shared socket below /mnt/wsl); the package
# creates the socket through systemd.
if [[ -L /var/run/docker.sock ]]; then
    sudo rm -f /var/run/docker.sock
    info 'removed: symlink /var/run/docker.sock'
fi

docker_config_changed="${FILE_CHANGED}"
if have_systemd; then
    sudo systemctl enable --now docker.service containerd.service >/dev/null
    if [[ "${docker_config_changed}" == true ]]; then sudo systemctl restart docker.service; fi
else
    warn 'Docker starts only once systemd runs (restart WSL).'
fi
unset docker_config_changed

# The docker group is equal to root rights.
if ! id -nG "${SETUP_USER}" | tr ' ' '\n' | grep -qx docker; then
    sudo usermod -aG docker "${SETUP_USER}"
    info "${SETUP_USER} added to the group docker (equal to root; log in again)."
fi
