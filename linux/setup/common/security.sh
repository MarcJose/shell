# shellcheck shell=bash
# Gitleaks, TruffleHog, Semgrep and Safe Chain against secrets and malicious packages
#------------------------------------------------------------------------------
# On Ubuntu from the releases on GitHub, checked by the checksum that GitHub names for the file.
security_tmp="$(mktemp -d)"
case "$(uname -m)" in
    x86_64) gitleaks_arch=x64; trufflehog_arch=amd64; safe_chain_arch=x64 ;;
    aarch64) gitleaks_arch=arm64; trufflehog_arch=arm64; safe_chain_arch=arm64 ;;
    *) die "Unsupported architecture: $(uname -m)" ;;
esac

# Arch has packages of both (packages/arch.txt and aur.txt).
if [[ "${SETUP_DISTRO}" != arch ]]; then
    release_binary gitleaks/gitleaks gitleaks "gitleaks_@V@_linux_${gitleaks_arch}.tar.gz"
    release_binary trufflesecurity/trufflehog trufflehog "trufflehog_@V@_linux_${trufflehog_arch}.tar.gz"
fi

#--- Semgrep ----------------------------------------------------------------------
# Also on Arch with pipx: semgrep-bin of the AUR does not start (December 2026), because Semgrep
# needs an older OpenTelemetry than Arch has.
if [[ -e "${HOME}/.local/bin/semgrep" ]]; then
    pipx upgrade semgrep >/dev/null || warn 'Semgrep: cannot update it.'
elif have semgrep; then
    info 'Semgrep is there, from another source.'
elif ! pipx install semgrep >/dev/null; then
    warn 'Semgrep: cannot install it, skipped.'
fi

#--- Safe Chain ---------------------------------------------------------------------
# Its own installer writes into ~/.zshrc, a link into the repository, which would stop the
# updates. linux/zshrc loads the script already; so let the setup run in another home and take
# only the scripts from there.
safe_chain_dir="${HOME}/.safe-chain"
safe_chain_home="${security_tmp}/home"

# safe_chain_scripts <program>: puts the scripts for the shells into ~/.safe-chain.
safe_chain_scripts() {
    mkdir -p "${safe_chain_home}"
    HOME="${safe_chain_home}" ZDOTDIR="${safe_chain_home}" "$1" setup >/dev/null || true
    [[ -r "${safe_chain_home}/.safe-chain/scripts/init-posix.sh" ]] \
        && install -D -m 0644 -t "${safe_chain_dir}/scripts" "${safe_chain_home}"/.safe-chain/scripts/*
}

if [[ "${SETUP_DISTRO}" == arch ]]; then
    aur_install safe-chain-bin
    if [[ -x /usr/bin/safe-chain ]]; then
        # From an earlier setup, and never updated.
        rm -f -- "${safe_chain_dir}/bin/safe-chain"
        safe_chain_scripts /usr/bin/safe-chain || warn 'Safe Chain: its setup failed, skipped.'
    fi
elif ! safe_chain_tag="$(github_latest_tag AikidoSec/safe-chain)" || [[ -z "${safe_chain_tag}" ]]; then
    warn 'Safe Chain: cannot find out the newest version, skipped.'
elif [[ -r "${safe_chain_dir}/scripts/init-posix.sh" ]] \
    && [[ "$("${safe_chain_dir}/bin/safe-chain" --version 2>/dev/null)" == *"${safe_chain_tag#v}"* ]]; then
    info "Safe Chain ${safe_chain_tag#v} is up to date."
elif github_download AikidoSec/safe-chain "${safe_chain_tag}" "safe-chain-linuxstatic-${safe_chain_arch}" "${security_tmp}/safe-chain"; then
    install -D -m 0755 "${security_tmp}/safe-chain" "${safe_chain_home}/.safe-chain/bin/safe-chain"
    if safe_chain_scripts "${safe_chain_home}/.safe-chain/bin/safe-chain"; then
        install -D -m 0755 "${security_tmp}/safe-chain" "${safe_chain_dir}/bin/safe-chain"
        info "Safe Chain ${safe_chain_tag#v} installed."
    else
        warn 'Safe Chain: its setup failed, skipped.'
    fi
else
    warn 'Safe Chain: cannot download it, skipped.'
fi

rm -rf -- "${security_tmp}"
unset security_tmp gitleaks_arch trufflehog_arch safe_chain_arch safe_chain_dir safe_chain_tag safe_chain_home
unset -f safe_chain_scripts
