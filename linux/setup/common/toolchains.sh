# shellcheck shell=bash
# Rust, Node.js (nvm)
#------------------------------------------------------------------------------
# No installer may touch ~/.zshrc, which is a link into the repository. The PATH
# entries come from linux/profile.

#--- Rust (rustup from the distribution) --------------------------------------------------------
if have rustup; then
    if rustup toolchain install stable --profile default --component rust-analyzer,rust-src,clippy,rustfmt; then
        rustup default stable
    else
        warn 'Rust: cannot download the toolchain, skipped.'
    fi
else
    warn 'rustup is not installed, Rust skipped.'
fi

#--- Node.js through nvm ----------------------------------------------------------
nvm_tag="$(github_latest_tag nvm-sh/nvm || true)"
if [[ -z "${nvm_tag}" ]]; then
    warn 'nvm: cannot find out the newest version, skipped.'
else
    if [[ ! -s "${NVM_DIR}/nvm.sh" ]] || [[ "$(cd "${NVM_DIR}" && git describe --tags 2>/dev/null)" != "${nvm_tag}" ]]; then
        # A fixed release tag instead of master; PROFILE=/dev/null keeps the installer away
        # from the shell files. If NVM_DIR is set, it has to exist already.
        mkdir -p "${NVM_DIR}"
        curl -fsSL --retry 3 "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_tag}/install.sh" \
            | PROFILE=/dev/null NVM_DIR="${NVM_DIR}" bash >/dev/null \
            && info "nvm ${nvm_tag}" || warn "nvm: cannot download ${nvm_tag}."
    fi
fi
if [[ -s "${NVM_DIR}/nvm.sh" ]]; then
    # nvm does not work with set -u.
    set +u
    # shellcheck disable=SC1091
    . "${NVM_DIR}/nvm.sh"
    if nvm install --lts --latest-npm >/dev/null && nvm alias default 'lts/*' >/dev/null && nvm use default >/dev/null \
        && npm install --global --no-fund --no-audit dotenv-cli@7.4.4 node-gyp sass >/dev/null; then
        info "Node $(node --version), npm $(npm --version)"
    else
        warn 'Node.js: cannot download it completely. Run the setup again later: --only toolchains'
    fi
    set -u
fi
unset nvm_tag
