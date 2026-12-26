# shellcheck shell=bash
# Rust, Node.js (nvm), Deno, Bun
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

#--- Deno and Bun from GitHub releases (with checksum) ---------------------------------
tc_tmp="$(mktemp -d)"
case "$(uname -m)" in
    x86_64) deno_target=x86_64-unknown-linux-gnu; bun_target=linux-x64 ;;
    aarch64) deno_target=aarch64-unknown-linux-gnu; bun_target=linux-aarch64 ;;
esac

deno_tag="$(github_latest_tag denoland/deno)"
if [[ -n "${deno_tag}" && "$("${HOME}/.deno/bin/deno" --version 2>/dev/null | awk 'NR==1{print "v"$2}')" != "${deno_tag}" ]]; then
    base="https://github.com/denoland/deno/releases/download/${deno_tag}"
    sha="$(curl -fsSL --retry 3 "${base}/deno-${deno_target}.zip.sha256sum" | awk '{print $1}')"
    download_verified "${base}/deno-${deno_target}.zip" "${tc_tmp}/deno.zip" "${sha}"
    unzip -q -o "${tc_tmp}/deno.zip" -d "${tc_tmp}/deno"
    install -D -m 0755 "${tc_tmp}/deno/deno" "${HOME}/.deno/bin/deno"
    info "Deno ${deno_tag}"
fi

bun_tag="$(github_latest_tag oven-sh/bun)"
if [[ -n "${bun_tag}" && "bun-v$("${BUN_INSTALL}/bin/bun" --version 2>/dev/null)" != "${bun_tag}" ]]; then
    base="https://github.com/oven-sh/bun/releases/download/${bun_tag}"
    sha="$(curl -fsSL --retry 3 "${base}/SHASUMS256.txt" | awk -v f="bun-${bun_target}.zip" '$2 == f {print $1}')"
    download_verified "${base}/bun-${bun_target}.zip" "${tc_tmp}/bun.zip" "${sha}"
    unzip -q -o "${tc_tmp}/bun.zip" -d "${tc_tmp}"
    install -D -m 0755 "${tc_tmp}/bun-${bun_target}/bun" "${BUN_INSTALL}/bin/bun"
    ln -sf bun "${BUN_INSTALL}/bin/bunx"
    info "Bun ${bun_tag#bun-}"
fi

rm -rf -- "${tc_tmp}"
unset tc_tmp deno_target bun_target deno_tag bun_tag base sha
