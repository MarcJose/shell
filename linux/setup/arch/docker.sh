# shellcheck shell=bash
# Docker Engine from the packages of Arch
#------------------------------------------------------------------------------
pacman_install_available docker docker-buildx docker-compose

# shellcheck source=../common/docker-config.sh
. "${SETUP_DIR}/common/docker-config.sh"
