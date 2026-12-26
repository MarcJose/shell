# shellcheck shell=bash
# Development and system packages from packages/dev.txt
#------------------------------------------------------------------------------
mapfile -t dev_packages < <(read_package_list dev.txt)
# No use on WSL: kernel tools of the host. Useful on a native system.
[[ "${IS_WSL}" == true ]] || dev_packages+=(linux-tools-generic)
# debsecan and logwatch bring in Postfix, which accepts mail from the whole network
# unless told otherwise. An existing installation stays as it is.
if ! dpkg -s postfix >/dev/null 2>&1; then
    echo 'postfix postfix/main_mailer_type select Local only' | sudo debconf-set-selections
fi
apt_install_available "${dev_packages[@]}"
