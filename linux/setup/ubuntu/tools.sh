# shellcheck shell=bash
# Tools outside of apt: AWS CLI, Session Manager plugin, TFLint, zsh plugins and more
#------------------------------------------------------------------------------
# The AWS CLI is checked by its GPG signature against the pinned fingerprint, TFLint
# against the checksums of its release, and the others by the checksum that GitHub names.
AWS_CLI_FINGERPRINT='FB5DB77FD5C118B80511ADA8A6310ACC4672475C'

tools_tmp="$(mktemp -d)"
case "$(dpkg --print-architecture)" in
    amd64) aws_arch=x86_64; ssm_arch=ubuntu_64bit; go_arch=amd64; uname_arch=x86_64; vale_arch=64-bit; suffix= ;;
    arm64) aws_arch=aarch64; ssm_arch=ubuntu_arm64; go_arch=arm64; uname_arch=arm64; vale_arch=arm64; suffix=-arm64 ;;
    *) die "Unsupported architecture: $(dpkg --print-architecture)" ;;
esac

#--- AWS CLI v2 ----------------------------------------------------------------
aws_zip="${tools_tmp}/awscliv2.zip"
curl -fsSL --retry 3 "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip" -o "${aws_zip}" || true
curl -fsSL --retry 3 "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip.sig" -o "${aws_zip}.sig" || true
mkdir -m 700 "${tools_tmp}/gnupg"
curl -fsSL --retry 3 "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x${AWS_CLI_FINGERPRINT}" \
    | GNUPGHOME="${tools_tmp}/gnupg" gpg --batch --quiet --import 2>/dev/null || true
# The key expires regularly and AWS extends it; what matters is that exactly this key
# made the signature.
aws_signer="$(GNUPGHOME="${tools_tmp}/gnupg" gpg --batch --status-fd 1 --verify "${aws_zip}.sig" "${aws_zip}" 2>/dev/null \
    | awk '$2 == "VALIDSIG" { print $12 }' || true)"
if [[ "${aws_signer}" == "${AWS_CLI_FINGERPRINT}" ]]; then
    unzip -q "${aws_zip}" -d "${tools_tmp}"
    if have aws; then
        sudo "${tools_tmp}/aws/install" --update
    else
        sudo "${tools_tmp}/aws/install"
    fi
    info "$(aws --version)"
else
    warn 'AWS CLI: cannot download it or verify the signature, not installed.'
fi

#--- Session Manager Plugin -----------------------------------------------------
# AWS signs the package in no way that apt can check; downloaded over HTTPS.
if ! have session-manager-plugin; then
    if curl -fsSL --retry 3 "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/${ssm_arch}/session-manager-plugin.deb" \
        -o "${tools_tmp}/session-manager-plugin.deb"; then
        apt_get install "${tools_tmp}/session-manager-plugin.deb"
    else
        warn 'Session Manager plugin: cannot download it, skipped.'
    fi
fi

#--- TFLint ---------------------------------------------------------------------
tflint_tag="$(github_latest_tag terraform-linters/tflint || true)"
if [[ -z "${tflint_tag}" ]]; then
    warn 'TFLint: cannot find out the newest version, skipped.'
elif have tflint && [[ "$(tflint --version | sed -n '1s/.*version \([0-9.]*\).*/v\1/p')" == "${tflint_tag}" ]]; then
    info "TFLint ${tflint_tag} is up to date."
else
    tflint_base="https://github.com/terraform-linters/tflint/releases/download/${tflint_tag}"
    curl -fsSL --retry 3 "${tflint_base}/checksums.txt" -o "${tools_tmp}/tflint.sums" || : > "${tools_tmp}/tflint.sums"
    tflint_sha="$(awk -v f="tflint_linux_${go_arch}.zip" '$2 == f { print $1 }' "${tools_tmp}/tflint.sums")"
    if [[ -z "${tflint_sha}" ]]; then
        warn 'TFLint: no checksum for the release, skipped.'
    elif download_verified "${tflint_base}/tflint_linux_${go_arch}.zip" "${tools_tmp}/tflint.zip" "${tflint_sha}"; then
        unzip -q -o "${tools_tmp}/tflint.zip" -d "${tools_tmp}/tflint"
        sudo install -m 0755 "${tools_tmp}/tflint/tflint" /usr/local/bin/tflint
        info "TFLint ${tflint_tag} installed."
    else
        warn 'TFLint: cannot download it, skipped.'
    fi
fi

#--- zsh-history-substring-search ------------------------------------------------
# The package from dev.txt, otherwise a fixed release tag in the user's folder
# (linux/zshrc looks in both places).
if [[ ! -r /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh ]] \
   || ! dpkg -S /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh >/dev/null 2>&1; then
    plugin_dir="${XDG_DATA_HOME}/zsh/plugins/zsh-history-substring-search"
    if [[ ! -d "${plugin_dir}/.git" ]]; then
        if git clone --quiet --depth 1 --branch v1.1.0 \
            https://github.com/zsh-users/zsh-history-substring-search.git "${plugin_dir}"; then
            info "zsh-history-substring-search v1.1.0 to ${plugin_dir}"
        else
            warn 'zsh-history-substring-search: cannot download it, skipped.'
        fi
    fi
fi

#--- zsh-completions --------------------------------------------------------------
plugin_dir="${XDG_DATA_HOME}/zsh/plugins/zsh-completions"
if [[ ! -d "${plugin_dir}/.git" ]]; then
    if git clone --quiet --depth 1 --branch 0.36.0 \
        https://github.com/zsh-users/zsh-completions.git "${plugin_dir}" 2>/dev/null; then
        info "zsh-completions 0.36.0 to ${plugin_dir}"
    else
        warn 'zsh-completions: cannot download it, skipped.'
    fi
fi

#--- Helm -------------------------------------------------------------------------
helm_tag="$(github_latest_tag helm/helm || true)"
helm_url="https://get.helm.sh/helm-${helm_tag}-linux-${go_arch}.tar.gz"
if have helm && [[ -n "${helm_tag}" ]] && program_has_version helm "${helm_tag#v}"; then
    info "helm ${helm_tag#v} is up to date."
elif [[ -n "${helm_tag}" ]] && helm_sha="$(curl -fsSL --retry 3 "${helm_url}.sha256sum" | cut -d' ' -f1)" \
    && download_verified "${helm_url}" "${tools_tmp}/helm.tar.gz" "${helm_sha}"; then
    tar -xzf "${tools_tmp}/helm.tar.gz" -C "${tools_tmp}"
    sudo install -m 0755 "${tools_tmp}/linux-${go_arch}/helm" /usr/local/bin/helm
    info "helm ${helm_tag#v} installed."
else
    warn 'helm: cannot download it, skipped.'
fi

#--- From GitHub ------------------------------------------------------------------
rust_arch="$(uname -m)-unknown-linux-gnu"
release_binary nektos/act act "act_Linux_${uname_arch}.tar.gz"
release_binary rhysd/actionlint actionlint "actionlint_@V@_linux_${go_arch}.tar.gz"
release_binary argoproj/argo-cd argocd "argocd-linux-${go_arch}"
release_binary google/go-containerregistry crane "go-containerregistry_Linux_${uname_arch}.tar.gz"
release_binary anchore/grype grype "grype_@V@_linux_${go_arch}.tar.gz"
release_binary grafana/k6 k6 "k6-v@V@-linux-${go_arch}.tar.gz"
release_binary bitnami/sealed-secrets kubeseal "kubeseal-@V@-linux-${go_arch}.tar.gz"
release_binary google/osv-scanner osv-scanner "osv-scanner_linux_${go_arch}"
release_binary snyk/cli snyk "snyk-linux${suffix}"
release_binary astral-sh/uv uv "uv-${rust_arch}.tar.gz"
release_binary astral-sh/uv uvx "uv-${rust_arch}.tar.gz"
release_binary vale-cli/vale vale "vale_@V@_Linux_${vale_arch}.tar.gz"
release_binary zizmorcore/zizmor zizmor "zizmor-${rust_arch}.tar.gz"

#--- WSL ----------------------------------------------------------------------------
if [[ "${IS_WSL}" == true ]]; then
    release_binary mame/wsl2-ssh-agent wsl2-ssh-agent "wsl2-ssh-agent${suffix}"
    if have wsl-open; then
        info 'wsl-open is there.'
    elif download_verified https://github.com/4U6U57/wsl-open/archive/refs/tags/v2.2.1.tar.gz "${tools_tmp}/wsl-open.tar.gz" \
        0d831e624468967c3fdde361d5c0db02657e14cfcc73534bd6c4bbb6e9618667; then
        tar -xzf "${tools_tmp}/wsl-open.tar.gz" -C "${tools_tmp}"
        sudo install -m 0755 "${tools_tmp}/wsl-open-2.2.1/wsl-open.sh" /usr/local/bin/wsl-open
        info 'wsl-open 2.2.1 installed.'
    else
        warn 'wsl-open: cannot download it, skipped.'
    fi
    # Only the files, as the package of Arch does; its install.sh turns it on.
    if [[ -e /opt/wsl-hello-sudo/install.sh || "${go_arch}" != amd64 ]]; then
        info 'wsl-hello-sudo is there, or not made for this processor.'
    elif download_verified https://github.com/lzlrd/wsl-hello-sudo/releases/download/v3.0.0/release.tar.gz "${tools_tmp}/hello.tar.gz" \
        d24fb2750ef3e79242eafdeab13f536e19bf8164bfd9f8df7a666bafd0e72c4e; then
        sudo install -d -m 0755 /opt/wsl-hello-sudo
        sudo tar -xzf "${tools_tmp}/hello.tar.gz" -C /opt/wsl-hello-sudo --strip-components=1 --no-same-owner
        info 'wsl-hello-sudo 3.0.0 to /opt/wsl-hello-sudo'
    else
        warn 'wsl-hello-sudo: cannot download it, skipped.'
    fi
fi

rm -rf -- "${tools_tmp}"
unset uname_arch vale_arch suffix rust_arch helm_tag helm_url helm_sha
unset tools_tmp aws_arch ssm_arch go_arch aws_zip aws_signer tflint_tag tflint_base tflint_sha plugin_dir
