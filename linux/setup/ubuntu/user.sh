# shellcheck shell=bash
# Benutzer: Gruppen, Dotfiles, zsh, SSH, Git, GnuPG, Editor-Configs
#------------------------------------------------------------------------------

#--- Gruppen --------------------------------------------------------------------
# Ohne "disk": Rohzugriff auf alle Blockgeraete ist root-gleich.
for group in sudo video render input audio plugdev kvm; do
    getent group "${group}" >/dev/null || continue
    if ! id -nG "${SETUP_USER}" | tr ' ' '\n' | grep -qx "${group}"; then
        sudo usermod -aG "${group}" "${SETUP_USER}"
        info "Gruppe: ${group}"
    fi
done
unset group

#--- Dotfiles und Shell ---------------------------------------------------------
# Dieses Setup laeuft aus dem Klon; install.sh verlinkt in genau diesen.
"${DOTFILES_DIR}/linux/install.sh" --quiet
mkdir -p "${HOME}/workspace" "${XDG_CONFIG_HOME}/git" "${XDG_CONFIG_HOME}/vim" "${XDG_CONFIG_HOME}/screen"
touch "${HOME}/.profile.local" "${HOME}/.zshrc.local"
if [[ "$(getent passwd "${SETUP_USER}" | cut -d: -f7)" != */zsh ]]; then
    sudo chsh -s "$(command -v zsh)" "${SETUP_USER}"
    info 'Standard-Shell: zsh'
fi

#--- SSH -------------------------------------------------------------------------
# cm: Sockets fuer ControlMaster; ohne das Verzeichnis bricht ssh ab.
install -d -m 0700 "${HOME}/.ssh" "${HOME}/.ssh/cm"
install_file_once ssh/config "${HOME}/.ssh/config" 0600
# Die Namen muessen zu IdentityFile in files/ssh/config passen: Wegen
# IdentitiesOnly bietet ssh andere Schluessel nicht an.
# Azure DevOps nimmt RSA-Schluessel.
for key in 'id_ed25519:ed25519:Standard' 'id_ecdsa_521:ecdsa:GitHub und GitLab' \
           'id_bitbucket:ed25519:Bitbucket' 'id_azure:rsa:Azure DevOps'; do
    IFS=: read -r key_file key_type key_label <<< "${key}"
    [[ -e "${HOME}/.ssh/${key_file}" ]] && continue
    confirm "SSH-Schluessel fuer ${key_label} anlegen (~/.ssh/${key_file})?" n || continue
    case "${key_type}" in
        rsa)   ssh-keygen -t rsa -b 4096 -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
        ecdsa) ssh-keygen -t ecdsa -b 521 -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
        *)     ssh-keygen -t ed25519 -a 100 -f "${HOME}/.ssh/${key_file}" -C '' ;;
    esac
done
unset key key_file key_type key_label

# Host-Schluessel der Git-Hoster nur ergaenzen, nie neu schreiben. ssh-keyscan
# vertraut beim ersten Mal; die Fingerprints werden zum Abgleich mit der Doku
# der Anbieter ausgegeben.
touch "${HOME}/.ssh/known_hosts"
chmod 0600 "${HOME}/.ssh/known_hosts"
for host in github.com gitlab.com bitbucket.org ssh.dev.azure.com; do
    ssh-keygen -F "${host}" -f "${HOME}/.ssh/known_hosts" >/dev/null && continue
    if scanned="$(ssh-keyscan -T 10 -t ed25519,rsa "${host}" 2>/dev/null)" && [[ -n "${scanned}" ]]; then
        printf '%s\n' "${scanned}" >> "${HOME}/.ssh/known_hosts"
        info "known_hosts: ${host} (Fingerprints mit der Doku des Anbieters vergleichen)"
        printf '%s\n' "${scanned}" | ssh-keygen -l -f - | sed 's/^/      /'
    else
        warn "ssh-keyscan ${host} fehlgeschlagen."
    fi
done
unset host scanned
# Private Schluessel und config nur fuer den Benutzer.
find "${HOME}/.ssh" -maxdepth 1 -type f \( \( -name 'id_*' ! -name '*.pub' \) -o -name config \) -exec chmod 0600 {} +

#--- Git -------------------------------------------------------------------------
# Gemeinsame Einstellungen kommen per include aus dem Repository; Name,
# E-Mail und Schluessel sind persoenlich und bleiben in dieser Datei.
git_include="${DOTFILES_DIR}/configs/git/config"
printf '%s\n' \
    '[include]' \
    "    path = ${git_include}" \
    '' \
    '# Persoenliche Angaben eintragen. Ohne signingkey schlagen Commits fehl,' \
    '# weil configs/git/config das Signieren einschaltet.' \
    '#[user]' \
    '#    name = Firstname Lastname' \
    '#    email = me@example.org' \
    '#    signingkey = <GPG key id>' \
    | write_file_once "${XDG_CONFIG_HOME}/git/config"
if ! git config --file "${XDG_CONFIG_HOME}/git/config" --get-all include.path 2>/dev/null | grep -qxF "${git_include}"; then
    warn "${XDG_CONFIG_HOME}/git/config bindet ${git_include} nicht ein. Ergaenzen mit: git config --global --add include.path '${git_include}'"
fi
unset git_include

#--- wget, npm, Cargo, AWS --------------------------------------------------------
# Platzhalter @XDG_*@ in Vorlagen durch die echten Pfade ersetzen.
expand_xdg() {
    sed -e "s#@XDG_CONFIG_HOME@#${XDG_CONFIG_HOME}#g" -e "s#@XDG_CACHE_HOME@#${XDG_CACHE_HOME}#g" \
        -e "s#@XDG_STATE_HOME@#${XDG_STATE_HOME}#g" -e "s#@XDG_DATA_HOME@#${XDG_DATA_HOME}#g" \
        "${SETUP_FILES}/$1"
}
# Das alte Setup schrieb "hsts-file = 0", also eine Datei namens 0. Nur diese
# eine Zeile ersetzen, den Rest der Datei lassen.
if grep -qx 'hsts-file = 0' "${XDG_CONFIG_HOME}/wgetrc" 2>/dev/null; then
    sed "s#^hsts-file = 0\$#hsts-file = ${XDG_CACHE_HOME}/wget-hsts#" "${XDG_CONFIG_HOME}/wgetrc" \
        | write_file "${XDG_CONFIG_HOME}/wgetrc"
else
    expand_xdg wgetrc | write_file_once "${XDG_CONFIG_HOME}/wgetrc"
fi
# Eine vorhandene npmrc bleibt, wie sie ist. Steht dort prefix= und wird nvm
# benutzt, beschwert sich nvm; das entscheidet der Benutzer selbst.
expand_xdg npmrc | write_file_once "${XDG_CONFIG_HOME}/npm/npmrc"
if grep -q '^prefix=' "${XDG_CONFIG_HOME}/npm/npmrc" 2>/dev/null; then
    warn "${XDG_CONFIG_HOME}/npm/npmrc setzt prefix=; nvm (Modul toolchains) arbeitet damit nicht. Zeile bei Bedarf selbst entfernen."
fi
unset -f expand_xdg
install_file_once cargo-config.toml "${CARGO_HOME}/config.toml"
install_file_once aws-config "${XDG_CONFIG_HOME}/aws/config" 0600
printf '%s\n' '[default]' 'aws_access_key_id =' 'aws_secret_access_key =' \
    | write_file_once "${XDG_CONFIG_HOME}/aws/credentials" 0600
chmod 0600 "${XDG_CONFIG_HOME}/aws/credentials"

#--- Editoren ---------------------------------------------------------------------
install_file_once vimrc "${XDG_CONFIG_HOME}/vim/vimrc"
install_file_once screenrc "${XDG_CONFIG_HOME}/screen/screenrc"

#--- GnuPG ------------------------------------------------------------------------
install -d -m 0700 "${GNUPGHOME}"
install_file_once gnupg/gpg.conf "${GNUPGHOME}/gpg.conf" 0600
install_file_once gnupg/gpg-agent.conf "${GNUPGHOME}/gpg-agent.conf" 0600
# Den Agenten nur neu laden, wenn seine Konfiguration gerade neu ist.
if [[ "${FILE_CHANGED}" == true ]]; then
    gpgconf --reload gpg-agent 2>/dev/null || true
fi
install_file_once gnupg/dirmngr.conf "${GNUPGHOME}/dirmngr.conf" 0600
if [[ -d "${HOME}/.gnupg" && "${HOME}/.gnupg" != "${GNUPGHOME}" && -n "$(ls -A "${HOME}/.gnupg" 2>/dev/null)" ]]; then
    warn "${HOME}/.gnupg ist nicht leer, benutzt wird aber ${GNUPGHOME}. Inhalt pruefen und umziehen."
fi
if [[ -z "$(gpg --list-secret-keys 2>/dev/null)" ]] && confirm 'Neuen GPG-Schluessel anlegen?' n; then
    gpg --full-generate-key
fi

#--- Aufraeumen ---------------------------------------------------------------------
# Nur Markierungsdateien von Ubuntu, keine Verlaeufe oder Caches.
rm -f "${HOME}/.sudo_as_admin_successful" "${HOME}/.motd_shown"
