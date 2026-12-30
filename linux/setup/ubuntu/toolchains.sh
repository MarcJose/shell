# shellcheck shell=bash
# Rust, Node.js (nvm)
#------------------------------------------------------------------------------
# No installer may touch ~/.zshrc, which is a link into the repository. The PATH
# entries come from linux/profile.

#--- Rust (rustup from apt) --------------------------------------------------------
if have rustup; then
    rustup toolchain install stable --profile default --component rust-analyzer,rust-src,clippy,rustfmt
    rustup default stable
else
    warn 'rustup is not installed, Rust skipped.'
fi

#--- Node.js through nvm ----------------------------------------------------------
nvm_tag="$(github_latest_tag nvm-sh/nvm)"
if [[ -z "${nvm_tag}" ]]; then
    warn 'nvm: cannot find out the newest version, skipped.'
else
    if [[ ! -s "${NVM_DIR}/nvm.sh" ]] || [[ "$(cd "${NVM_DIR}" && git describe --tags 2>/dev/null)" != "${nvm_tag}" ]]; then
        # A fixed release tag instead of master; PROFILE=/dev/null keeps the installer away
        # from the shell files. If NVM_DIR is set, it has to exist already.
        mkdir -p "${NVM_DIR}"
        curl -fsSL --retry 3 "https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_tag}/install.sh" \
            | PROFILE=/dev/null NVM_DIR="${NVM_DIR}" bash >/dev/null
        info "nvm ${nvm_tag}"
    fi
    # nvm does not work with set -u.
    set +u
    # shellcheck disable=SC1091
    . "${NVM_DIR}/nvm.sh"
    nvm install --lts --latest-npm >/dev/null
    nvm alias default 'lts/*' >/dev/null
    nvm use default >/dev/null
    npm install --global --no-fund --no-audit dotenv-cli@7.4.4 node-gyp sass >/dev/null
    set -u
    info "Node $(node --version), npm $(npm --version)"
fi
unset nvm_tag
