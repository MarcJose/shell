# shellcheck shell=bash
# System aktualisieren und Grundwerkzeuge installieren
#------------------------------------------------------------------------------
apt_get update
apt_get full-upgrade
mapfile -t base_packages < <(read_package_list base.txt)
apt_install_available "${base_packages[@]}"
apt_get autoremove --purge
