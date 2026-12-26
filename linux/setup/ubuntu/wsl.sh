# shellcheck shell=bash
# WSL: /etc/wsl.conf (systemd, drives, interop, default user)
#------------------------------------------------------------------------------
if [[ "${IS_WSL}" != true ]]; then
    info 'Not on WSL, skipped.'
    return 0
fi

# Set single keys only: the Ubuntu image brings a wsl.conf, and its other entries stay.
ini_set /etc/wsl.conf boot systemd true
ini_set /etc/wsl.conf automount enabled true
ini_set /etc/wsl.conf automount options '"metadata,umask=22,fmask=11"'
ini_set /etc/wsl.conf automount mountFsTab true
ini_set /etc/wsl.conf interop enabled true
# Do not append the Windows PATH: faster completion, no mix-up with .exe files.
ini_set /etc/wsl.conf interop appendWindowsPath false
ini_set /etc/wsl.conf user default "${SETUP_USER}"
# WSL generates resolv.conf itself (DNS tunneling, works with VPNs).
ini_set /etc/wsl.conf network generateResolvConf true

# The old setup wrote resolv.conf with fixed servers and locked it with chattr +i.
# Unlock it; WSL replaces the file on the next start.
for f in /etc/resolv.conf /etc/resolv.conf.head; do
    if [[ -e "${f}" && ! -L "${f}" ]] && lsattr -d "${f}" 2>/dev/null | awk '{exit !($1 ~ /i/)}'; then
        sudo chattr -i "${f}"
        info "entsperrt: ${f}"
    fi
done
sudo rm -f /etc/resolv.conf.head /etc/systemd/resolved.conf.d/custom.conf
unset f

info 'For the Windows side (.wslconfig), see docs/usage.md: networkingMode=mirrored, dnsTunneling=true.'
