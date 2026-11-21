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

__npiperelay="${__win_c}/Program Files/npiperelay/npiperelay.exe"
if [ -n "${SSH_AUTH_SOCK:-}" ] && [ -x "${__npiperelay}" ] && command -v socat >/dev/null 2>&1; then
    # Laeuft schon ein Relay auf dem Socket? Dann nichts tun.
    if ! ss -xl 2>/dev/null | grep -qF -- "${SSH_AUTH_SOCK}"; then
        rm -f -- "${SSH_AUTH_SOCK}"
        (setsid socat "UNIX-LISTEN:${SSH_AUTH_SOCK},fork,umask=077" \
            "EXEC:\"${__npiperelay}\" -ei -s //./pipe/openssh-ssh-agent,nofork" &) >/dev/null 2>&1
    fi
fi
unset __win_c __win_openssh __npiperelay
true
