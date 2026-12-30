# shellcheck shell=bash
# yay, and from the AUR what the package sources do not have (packages/aur.txt)
#------------------------------------------------------------------------------
# Anybody can upload to the AUR, and nobody checks it. So only what the list names.
mapfile -t aur_packages < <(read_package_list aur.txt)
# wsl-hello-sudo only puts its files into /opt; it does not touch the login by itself.
[[ "${IS_WSL}" != true ]] || aur_packages+=(wsl2-ssh-agent-bin wsl-open wsl-hello-sudo-bin)
aur_install "${aur_packages[@]}"
unset aur_packages
