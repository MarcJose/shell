# shellcheck shell=bash
# Docker Engine from the Docker source
#------------------------------------------------------------------------------
apt_install_available docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin \
    || warn 'Docker could not be downloaded.'
if ! have dockerd; then
    warn 'Docker is not installed. Run the setup again later: --only repos,docker'
    return 0
fi

# shellcheck source=../common/docker-config.sh
. "${SETUP_DIR}/common/docker-config.sh"
