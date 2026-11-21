# shellcheck shell=bash
#==============================================================================
# WSL (Ubuntu 26.04): Ubuntu-Aliase plus SSH ueber den Windows-Agenten
#==============================================================================
# Die Schluessel liegen im ssh-agent von Windows (z. B. aus KeePassXC). Zwei
# Wege dorthin:
#   1. ssh, scp usw. direkt als Windows-Programme (Aliase unten); git nutzt
#      dasselbe ueber GIT_SSH_COMMAND.
#   2. Fuer Linux-Programme, die SSH_AUTH_SOCK lesen: ein Socket, den socat
#      ueber npiperelay.exe an die Named Pipe des Windows-Agenten weiterreicht.

# shellcheck source=ubuntu.sh
. "${DOTFILES_DIR}/linux/os/ubuntu.sh"

# wslpath einmal aufrufen, nicht je Alias.
# shellcheck disable=SC1003  # 'C:\' ist ein Windows-Pfad, kein Escape.
__win_c="$(wslpath 'C:\' 2>/dev/null)"
__win_c="${__win_c%/}"
__win_openssh="${__win_c}/Program Files/OpenSSH"

if [ -x "${__win_openssh}/ssh.exe" ]; then
    for __tool in scp sftp sftp-server ssh ssh-add ssh-agent ssh-keygen ssh-keyscan ssh-pkcs11-helper ssh-shellhost ssh-sk-helper sshd; do
        # shellcheck disable=SC2139  # Pfad soll beim Definieren feststehen.
        [ -x "${__win_openssh}/${__tool}.exe" ] && alias "${__tool}=\"${__win_openssh}/${__tool}.exe\""
    done
    unset __tool
    export GIT_SSH_COMMAND="\"${__win_openssh}/ssh.exe\""
fi

# npiperelay kommt per winget (albertony.npiperelay, siehe
# windows/configuration.winget) unter WinGet\Packages an, je nach Scope fuer
# den Rechner oder den Windows-Benutzer; der alte Pfad aus install.ps1 zuletzt.
# Nur das eigene Windows-Profil durchsuchen, nie C:\Users\*: sonst koennte ein
# anderer Windows-Benutzer dort eine npiperelay.exe ablegen, die diese Shell
# dann ausfuehrt.
__win_userprofile() {
    local cache="${XDG_CACHE_HOME:-${HOME}/.cache}/dotfiles/win-userprofile"
    if [ -r "${cache}" ]; then
        cat "${cache}"
        return 0
    fi
    local profile
    profile="$(cmd.exe /d /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
    [ -n "${profile}" ] || return 1
    profile="$(wslpath -u "${profile}" 2>/dev/null)" || return 1
    mkdir -p "$(dirname "${cache}")" && printf '%s\n' "${profile}" > "${cache}"
    printf '%s\n' "${profile}"
}

__find_npiperelay() {
    # zsh bricht sonst bei einem Muster ohne Treffer ab ("no matches found").
    [ -n "${ZSH_VERSION:-}" ] && setopt local_options null_glob
    local candidate win_home
    # Rechnerweite Installation (Program Files, nur Admins schreiben dort).
    for candidate in \
        "${__win_c}"/Program\ Files/WinGet/Packages/albertony.npiperelay_*/npiperelay.exe \
        "${__win_c}/Program Files/npiperelay/npiperelay.exe"; do
        if [ -x "${candidate}" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    # Installation fuer den eigenen Windows-Benutzer.
    win_home="$(__win_userprofile)" || return 1
    for candidate in "${win_home}"/AppData/Local/Microsoft/WinGet/Packages/albertony.npiperelay_*/npiperelay.exe; do
        if [ -x "${candidate}" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}
# Nur suchen, wenn noch kein Relay auf dem Socket lauscht (meist laeuft es schon).
if [ -n "${SSH_AUTH_SOCK:-}" ] && command -v socat >/dev/null 2>&1 \
   && ! ss -xl 2>/dev/null | grep -qF -- "${SSH_AUTH_SOCK}"; then
    __npiperelay="$(__find_npiperelay || true)"
    if [ -n "${__npiperelay}" ]; then
        rm -f -- "${SSH_AUTH_SOCK}"
        (setsid socat "UNIX-LISTEN:${SSH_AUTH_SOCK},fork,umask=077" \
            "EXEC:\"${__npiperelay}\" -ei -s //./pipe/openssh-ssh-agent,nofork" &) >/dev/null 2>&1
    fi
fi
unset -f __find_npiperelay __win_userprofile
unset __win_c __win_openssh __npiperelay
true
