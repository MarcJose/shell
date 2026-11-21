# shellcheck shell=bash
# Docker Engine aus der Docker-Quelle
#------------------------------------------------------------------------------
apt_install_available docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Adresspools fuer Container-Netze: 10.200.0.0/16 statt 192.168.0.0/16,
# das mit den meisten Heimnetzen kollidiert. Kein Proxy, iptables bleibt an
# (sonst haben Container kein NAT).
write_file /etc/docker/daemon.json <<'JSON'
{
  "default-address-pools": [
    { "base": "10.200.0.0/16", "size": 24 }
  ]
}
JSON

# Symlink aus dem alten Setup (gemeinsamer Socket unter /mnt/wsl) entfernen;
# docker-ce legt den Socket per systemd selbst an.
if [[ -L /var/run/docker.sock ]]; then
    sudo rm -f /var/run/docker.sock
    info 'entfernt: Symlink /var/run/docker.sock'
fi

docker_config_changed="${FILE_CHANGED}"
if have_systemd; then
    sudo systemctl enable --now docker.service containerd.service >/dev/null
    [[ "${docker_config_changed}" == true ]] && sudo systemctl restart docker.service
else
    warn 'Docker startet erst, wenn systemd laeuft (WSL neu starten).'
fi
unset docker_config_changed

# Die Gruppe docker ist gleichbedeutend mit root-Rechten.
if ! id -nG "${SETUP_USER}" | tr ' ' '\n' | grep -qx docker; then
    sudo usermod -aG docker "${SETUP_USER}"
    info "${SETUP_USER} in Gruppe docker (root-gleich; neu anmelden)."
fi
