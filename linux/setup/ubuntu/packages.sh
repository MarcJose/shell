# shellcheck shell=bash
# Entwicklungs- und Systempakete aus packages/dev.txt
#------------------------------------------------------------------------------
mapfile -t dev_packages < <(read_package_list dev.txt)
# Unter WSL sinnlos: Kernelwerkzeuge des Hosts. Nativ nuetzlich.
[[ "${IS_WSL}" == true ]] || dev_packages+=(linux-tools-generic)
apt_install_available "${dev_packages[@]}"
