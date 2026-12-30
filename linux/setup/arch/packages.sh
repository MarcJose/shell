# shellcheck shell=bash
# Update the system and install the packages from packages/arch.txt
#------------------------------------------------------------------------------
# Arch does not support partial upgrades, so always all of it.
sudo pacman -Syu --noconfirm
mapfile -t arch_packages < <(read_package_list arch.txt)
pacman_install_available "${arch_packages[@]}"
unset arch_packages

[[ "${IS_WSL}" != true ]] || exclude_windows_drives

# The lists for "command not found"
if [[ -z "$(ls -A /var/cache/pkgfile 2>/dev/null)" ]]; then
    sudo pkgfile --update >/dev/null || warn 'pkgfile: cannot download its lists.'
fi
