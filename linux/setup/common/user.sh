# shellcheck shell=bash
# User: groups, dotfiles, zsh, SSH, Git, GnuPG, editor configuration
#------------------------------------------------------------------------------

#--- Groups ---------------------------------------------------------------------
# Without "disk": raw access to all block devices is equal to root.
for group in sudo video render input audio plugdev kvm; do
    getent group "${group}" >/dev/null || continue
    if ! id -nG "${SETUP_USER}" | tr ' ' '\n' | grep -qx "${group}"; then
        sudo usermod -aG "${group}" "${SETUP_USER}"
        info "group: ${group}"
    fi
done
unset group

#--- Dotfiles and shell ---------------------------------------------------------
# This setup runs from the clone; install.sh links into this very one.
"${DOTFILES_DIR}/linux/install.sh" --quiet
mkdir -p "${HOME}/workspace" "${XDG_CONFIG_HOME}/git" "${XDG_CONFIG_HOME}/vim" "${XDG_CONFIG_HOME}/screen"
touch "${HOME}/.profile.local" "${HOME}/.zshrc.local"
if [[ "$(getent passwd "${SETUP_USER}" | cut -d: -f7)" != */zsh ]]; then
    sudo chsh -s "$(command -v zsh)" "${SETUP_USER}"
    info 'default shell: zsh'
fi

#--- SSH -------------------------------------------------------------------------
# cm: sockets of ControlMaster; ssh fails without the directory.
install -d -m 0700 "${HOME}/.ssh" "${HOME}/.ssh/cm"
# The path of the agent is fixed here: with a variable in it, ssh fails where the variable is
# missing, such as in cron.
# On WSL, it is the agent of Windows, which refuses keys with a time limit.
add_keys=8h
[[ "${IS_WSL}" != true ]] || add_keys=yes
sed -e "s#@RUNTIME_DIR@#/run/user/$(id -u)#" -e "s/^\(  AddKeysToAgent  *\).*/\1${add_keys}/" \
    "${SETUP_FILES}/ssh/config" | ssh_known_algorithms \
    | write_file_once "${HOME}/.ssh/config" 0600
# The names have to match IdentityFile in files/ssh/config: because of
# IdentitiesOnly, ssh offers no other keys.
# Azure DevOps takes RSA keys.
ssh_keys=()
if ssh -Q key | grep -xF ssh-mldsa44-ed25519 >/dev/null; then
    ssh_keys+=('id_mldsa44_ed25519:mldsa44-ed25519:servers with post-quantum keys')
fi
for key in "${ssh_keys[@]}" 'id_ed25519:ed25519:default use' 'id_ecdsa_521:ecdsa:GitHub and GitLab' \
           'id_bitbucket:ed25519:Bitbucket' 'id_azure:rsa:Azure DevOps'; do
    IFS=: read -r key_file key_type key_label <<< "${key}"
    [[ -e "${HOME}/.ssh/${key_file}" ]] && continue
    confirm "Create an SSH key for ${key_label} (~/.ssh/${key_file})?" n || continue
    case "${key_type}" in
        rsa)   ssh-keygen -t rsa -b 4096 -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
        ecdsa) ssh-keygen -t ecdsa -b 521 -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
        *)     ssh-keygen -t "${key_type}" -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
    esac
done
unset add_keys ssh_keys key key_file key_type key_label

# Only add host keys of the Git hosts, never rewrite them. ssh-keyscan trusts on first
# use; the fingerprints are printed to compare them with the documentation of the
# providers.
touch "${HOME}/.ssh/known_hosts"
chmod 0600 "${HOME}/.ssh/known_hosts"
for host in github.com gitlab.com bitbucket.org ssh.dev.azure.com; do
    ssh-keygen -F "${host}" -f "${HOME}/.ssh/known_hosts" >/dev/null && continue
    if scanned="$(ssh-keyscan -T 10 -t ed25519,rsa "${host}" 2>/dev/null)" && [[ -n "${scanned}" ]]; then
        printf '%s\n' "${scanned}" >> "${HOME}/.ssh/known_hosts"
        info "known_hosts: ${host} (compare the fingerprints with the provider's documentation)"
        printf '%s\n' "${scanned}" | ssh-keygen -l -f - | sed 's/^/      /'
    else
        warn "ssh-keyscan ${host} failed."
    fi
done
unset host scanned
# Private keys and the config for the user only.
find "${HOME}/.ssh" -maxdepth 1 -type f \( \( -name 'id_*' ! -name '*.pub' \) -o -name config \) -exec chmod 0600 {} +

#--- Git -------------------------------------------------------------------------
# Shared settings come from the repository through an include; name, email and key are
# personal and stay in this file.
git_include="${DOTFILES_DIR}/configs/git/config"
printf '%s\n' \
    '[include]' \
    "    path = ${git_include}" \
    '' \
    '# Enter your personal data. Commits fail without a signingkey,' \
    '# as configs/git/config turns signing on.' \
    '#[user]' \
    '#    name = Firstname Lastname' \
    '#    email = me@example.org' \
    '#    signingkey = <GPG key id>' \
    | write_file_once "${XDG_CONFIG_HOME}/git/config"
if ! git config --file "${XDG_CONFIG_HOME}/git/config" --get-all include.path 2>/dev/null | grep -qxF "${git_include}"; then
    warn "${XDG_CONFIG_HOME}/git/config does not include ${git_include}. Add it with: git config --global --add include.path '${git_include}'"
fi
unset git_include

#--- wget, npm, Cargo, AWS --------------------------------------------------------
# Replace the placeholders @XDG_*@ in templates with the real paths.
expand_xdg() {
    sed -e "s#@XDG_CONFIG_HOME@#${XDG_CONFIG_HOME}#g" -e "s#@XDG_CACHE_HOME@#${XDG_CACHE_HOME}#g" \
        -e "s#@XDG_STATE_HOME@#${XDG_STATE_HOME}#g" -e "s#@XDG_DATA_HOME@#${XDG_DATA_HOME}#g" \
        "${SETUP_FILES}/$1"
}
# The old setup wrote "hsts-file = 0", a file with the name 0. Replace only this line
# and leave the rest of the file.
if grep -qx 'hsts-file = 0' "${XDG_CONFIG_HOME}/wgetrc" 2>/dev/null; then
    sed "s#^hsts-file = 0\$#hsts-file = ${XDG_CACHE_HOME}/wget-hsts#" "${XDG_CONFIG_HOME}/wgetrc" \
        | write_file "${XDG_CONFIG_HOME}/wgetrc"
else
    expand_xdg wgetrc | write_file_once "${XDG_CONFIG_HOME}/wgetrc"
fi
# An existing npmrc stays as it is. With prefix= in it, nvm complains; that is up to
# the user.
expand_xdg npmrc | write_file_once "${XDG_CONFIG_HOME}/npm/npmrc"
if grep -q '^prefix=' "${XDG_CONFIG_HOME}/npm/npmrc" 2>/dev/null; then
    warn "${XDG_CONFIG_HOME}/npm/npmrc sets prefix=, which nvm (module toolchains) does not work with. Remove the line if you use nvm."
fi
unset -f expand_xdg
install_file_once cargo-config.toml "${CARGO_HOME}/config.toml"
install_file_once aws-config "${XDG_CONFIG_HOME}/aws/config" 0600
printf '%s\n' '[default]' 'aws_access_key_id =' 'aws_secret_access_key =' \
    | write_file_once "${XDG_CONFIG_HOME}/aws/credentials" 0600
chmod 0600 "${XDG_CONFIG_HOME}/aws/credentials"

#--- Editors ----------------------------------------------------------------------
install_file_once vimrc "${XDG_CONFIG_HOME}/vim/vimrc"
install_file_once screenrc "${XDG_CONFIG_HOME}/screen/screenrc"

#--- GnuPG ------------------------------------------------------------------------
install -d -m 0700 "${GNUPGHOME}"
install_file_once gnupg/gpg.conf "${GNUPGHOME}/gpg.conf" 0600
install_file_once gnupg/gpg-agent.conf "${GNUPGHOME}/gpg-agent.conf" 0600
# Reload the agent only if its configuration is new.
if [[ "${FILE_CHANGED}" == true ]]; then
    gpgconf --reload gpg-agent 2>/dev/null || true
fi
install_file_once gnupg/dirmngr.conf "${GNUPGHOME}/dirmngr.conf" 0600
if [[ -d "${HOME}/.gnupg" && "${HOME}/.gnupg" != "${GNUPGHOME}" && -n "$(ls -A "${HOME}/.gnupg" 2>/dev/null)" ]]; then
    warn "${HOME}/.gnupg is not empty, but ${GNUPGHOME} is used. Check the content and move it."
fi
if [[ -z "$(gpg --list-secret-keys 2>/dev/null)" ]] && confirm 'Create a new GPG key?' n; then
    gpg --full-generate-key
fi

#--- Clean up -----------------------------------------------------------------------
# Only marker files of Ubuntu, no histories or caches.
rm -f "${HOME}/.sudo_as_admin_successful" "${HOME}/.motd_shown"
