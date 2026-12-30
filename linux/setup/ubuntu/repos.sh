# shellcheck shell=bash
# Vendor sources (deb822, keys in /etc/apt/keyrings)
#------------------------------------------------------------------------------
# Kubernetes channel; every minor version has a source of its own.
K8S_MINOR="${K8S_MINOR:-1.37}"

sudo install -d -m 0755 /etc/apt/keyrings

apt_repo docker \
    https://download.docker.com/linux/ubuntu/gpg \
    https://download.docker.com/linux/ubuntu "${UBUNTU_CODENAME}" stable
apt_repo hashicorp \
    https://apt.releases.hashicorp.com/gpg \
    https://apt.releases.hashicorp.com "${UBUNTU_CODENAME}" main
apt_repo trivy \
    https://aquasecurity.github.io/trivy-repo/deb/public.key \
    https://aquasecurity.github.io/trivy-repo/deb generic main
apt_repo github-cli \
    https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    https://cli.github.com/packages stable main
apt_repo azure-cli \
    https://packages.microsoft.com/keys/microsoft.asc \
    https://packages.microsoft.com/repos/azure-cli "${UBUNTU_CODENAME}" main
# Flat source: suite "/" and no components.
apt_repo kubernetes \
    "https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/Release.key" \
    "https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/" / ''

# Leftovers of the old setup.sh: keys in /usr/share/keyrings and the unsigned IBM
# source ([trusted=yes]); IBM now comes as a verified .deb.
for old in /usr/share/keyrings/hashicorp-archive-keyring.gpg /usr/share/keyrings/trivy.gpg \
           /etc/apt/keyrings/opentofu.gpg /etc/apt/keyrings/opentofu-repo.gpg \
           /etc/apt/keyrings/kubernetes-apt-keyring.gpg \
           /etc/apt/sources.list.d/ibmi-acs.list; do
    if [[ -e "${old}" ]]; then
        sudo rm -f -- "${old}"
        info "removed: ${old}"
    fi
done
unset old

apt_get update || warn 'Not all package sources could be read.'
