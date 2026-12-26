# shellcheck shell=bash
# Entwicklungs- und Systempakete aus packages/dev.txt
#------------------------------------------------------------------------------
mapfile -t dev_packages < <(read_package_list dev.txt)
# Unter WSL sinnlos: Kernelwerkzeuge des Hosts. Nativ nuetzlich.
[[ "${IS_WSL}" == true ]] || dev_packages+=(linux-tools-generic)
# debsecan und logwatch ziehen Postfix mit; ohne Vorgabe nimmt es Mail aus dem
# ganzen Netz an. Eine vorhandene Installation bleibt, wie sie ist.
if ! dpkg -s postfix >/dev/null 2>&1; then
    echo 'postfix postfix/main_mailer_type select Local only' | sudo debconf-set-selections
fi
apt_install_available "${dev_packages[@]}"
