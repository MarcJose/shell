# shellcheck shell=bash
# Update the system and install basic tools
#------------------------------------------------------------------------------
apt_get update
apt_get full-upgrade
mapfile -t base_packages < <(read_package_list base.txt)
apt_install_available "${base_packages[@]}"
apt_get autoremove --purge
