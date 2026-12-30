# shellcheck shell=bash
# yay, and from the AUR what the package sources do not have (packages/aur.txt)
#------------------------------------------------------------------------------
# Anybody can upload to the AUR, and nobody checks it. So only what the list names.
if ! have yay; then
    yay_dir="$(mktemp -d)"
    if git clone --quiet --depth 1 https://aur.archlinux.org/yay-bin.git "${yay_dir}/yay-bin" \
        && (cd "${yay_dir}/yay-bin" && makepkg --syncdeps --install --noconfirm); then
        info 'yay installed.'
    else
        warn 'yay: cannot install it, so nothing from the AUR.'
    fi
    rm -rf -- "${yay_dir}"
    unset yay_dir
fi
mapfile -t aur_packages < <(read_package_list aur.txt)
aur_install "${aur_packages[@]}"
unset aur_packages
