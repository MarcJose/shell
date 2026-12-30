# shellcheck shell=bash
# Update the system and install basic tools
#------------------------------------------------------------------------------
# A vendor source of an earlier run that does not answer must not stop the setup.
apt_get update || warn 'Not all package sources could be read.'
apt_get full-upgrade || warn 'Not all packages could be upgraded.'
mapfile -t base_packages < <(read_package_list base.txt)
apt_install_available "${base_packages[@]}"
apt_get autoremove --purge
