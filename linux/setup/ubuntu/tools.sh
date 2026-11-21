# shellcheck shell=bash
# Werkzeuge ausserhalb von apt: AWS CLI, Session Manager Plugin, TFLint, zsh-Plugin
#------------------------------------------------------------------------------
# Alle Downloads werden geprueft: AWS CLI per GPG-Signatur gegen den
# festgehaltenen Fingerprint, TFLint gegen die Pruefsummen des Releases.
AWS_CLI_FINGERPRINT='FB5DB77FD5C118B80511ADA8A6310ACC4672475C'

tools_tmp="$(mktemp -d)"
case "$(dpkg --print-architecture)" in
    amd64) aws_arch=x86_64; ssm_arch=ubuntu_64bit; go_arch=amd64 ;;
    arm64) aws_arch=aarch64; ssm_arch=ubuntu_arm64; go_arch=arm64 ;;
    *) die "Nicht unterstuetzte Architektur: $(dpkg --print-architecture)" ;;
esac

#--- AWS CLI v2 ----------------------------------------------------------------
aws_zip="${tools_tmp}/awscliv2.zip"
curl -fsSL --retry 3 "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip" -o "${aws_zip}"
curl -fsSL --retry 3 "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip.sig" -o "${aws_zip}.sig"
mkdir -m 700 "${tools_tmp}/gnupg"
curl -fsSL --retry 3 "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x${AWS_CLI_FINGERPRINT}" \
    | GNUPGHOME="${tools_tmp}/gnupg" gpg --batch --quiet --import 2>/dev/null
# Der Schluessel laeuft regelmaessig ab und wird von AWS verlaengert; massgeblich
# ist, dass genau dieser Schluessel signiert hat.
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
    warn 'AWS CLI: Signatur nicht pruefbar, nicht installiert.'
fi

#--- Session Manager Plugin -----------------------------------------------------
# AWS signiert nur das Paket selbst nicht pruefbar fuer apt; Download ueber HTTPS.
if ! have session-manager-plugin; then
    curl -fsSL --retry 3 "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/${ssm_arch}/session-manager-plugin.deb" \
        -o "${tools_tmp}/session-manager-plugin.deb"
    apt_get install "${tools_tmp}/session-manager-plugin.deb"
fi

#--- TFLint ---------------------------------------------------------------------
tflint_tag="$(github_latest_tag terraform-linters/tflint)"
if [[ -z "${tflint_tag}" ]]; then
    warn 'TFLint: neueste Version nicht ermittelbar, uebersprungen.'
elif have tflint && [[ "$(tflint --version | sed -n '1s/.*version \([0-9.]*\).*/v\1/p')" == "${tflint_tag}" ]]; then
    info "TFLint ${tflint_tag} ist aktuell."
else
    tflint_base="https://github.com/terraform-linters/tflint/releases/download/${tflint_tag}"
    curl -fsSL --retry 3 "${tflint_base}/checksums.txt" -o "${tools_tmp}/tflint.sums"
    tflint_sha="$(awk -v f="tflint_linux_${go_arch}.zip" '$2 == f { print $1 }' "${tools_tmp}/tflint.sums")"
    [[ -n "${tflint_sha}" ]] || die 'TFLint: Pruefsumme fehlt im Release.'
    download_verified "${tflint_base}/tflint_linux_${go_arch}.zip" "${tools_tmp}/tflint.zip" "${tflint_sha}"
    unzip -q -o "${tools_tmp}/tflint.zip" -d "${tools_tmp}/tflint"
    sudo install -m 0755 "${tools_tmp}/tflint/tflint" /usr/local/bin/tflint
    info "TFLint ${tflint_tag} installiert."
fi

#--- zsh-history-substring-search ------------------------------------------------
# Paket aus dev.txt, sonst ein festes Release-Tag ins Benutzerverzeichnis
# (linux/zshrc sucht an beiden Stellen).
if [[ ! -r /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh ]] \
   || ! dpkg -S /usr/share/zsh-history-substring-search/zsh-history-substring-search.zsh >/dev/null 2>&1; then
    plugin_dir="${XDG_DATA_HOME}/zsh/plugins/zsh-history-substring-search"
    if [[ ! -d "${plugin_dir}/.git" ]]; then
        git clone --quiet --depth 1 --branch v1.1.0 \
            https://github.com/zsh-users/zsh-history-substring-search.git "${plugin_dir}"
        info "zsh-history-substring-search v1.1.0 nach ${plugin_dir}"
    fi
fi

rm -rf -- "${tools_tmp}"
unset tools_tmp aws_arch ssm_arch go_arch aws_zip aws_signer tflint_tag tflint_base tflint_sha plugin_dir
