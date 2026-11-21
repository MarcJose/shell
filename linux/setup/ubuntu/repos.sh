# shellcheck shell=bash
# Herstellerquellen (deb822, Schluessel unter /etc/apt/keyrings)
#------------------------------------------------------------------------------
# Kubernetes-Kanal; jeder Minor-Stand hat eine eigene Quelle.
K8S_MINOR="${K8S_MINOR:-1.37}"

sudo install -d -m 0755 /etc/apt/keyrings

apt_repo docker \
    https://download.docker.com/linux/ubuntu/gpg \
    https://download.docker.com/linux/ubuntu "${UBUNTU_CODENAME}" stable
apt_repo hashicorp \
    https://apt.releases.hashicorp.com/gpg \
    https://apt.releases.hashicorp.com "${UBUNTU_CODENAME}" main
apt_repo opentofu \
    https://packages.opentofu.org/opentofu/tofu/gpgkey \
    https://packages.opentofu.org/opentofu/tofu/any/ any main
apt_repo trivy \
    https://aquasecurity.github.io/trivy-repo/deb/public.key \
    https://aquasecurity.github.io/trivy-repo/deb generic main
# Flache Quelle: Suite "/" und keine Komponenten.
apt_repo kubernetes \
    "https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/Release.key" \
    "https://pkgs.k8s.io/core:/stable:/v${K8S_MINOR}/deb/" / ''

# Reste aus dem alten setup.sh: Schluessel unter /usr/share/keyrings und die
# unsignierte IBM-Quelle ([trusted=yes]); IBM kommt jetzt als geprueftes .deb.
for old in /usr/share/keyrings/hashicorp-archive-keyring.gpg /usr/share/keyrings/trivy.gpg \
           /etc/apt/keyrings/opentofu.gpg /etc/apt/keyrings/opentofu-repo.gpg \
           /etc/apt/keyrings/kubernetes-apt-keyring.gpg /etc/apt/keyrings/docker.asc \
           /etc/apt/sources.list.d/ibmi-acs.list; do
    if [[ -e "${old}" ]]; then
        sudo rm -f -- "${old}"
        info "entfernt: ${old}"
    fi
done
unset old

apt_get update
