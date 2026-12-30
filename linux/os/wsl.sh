# shellcheck shell=bash
#==============================================================================
# WSL: the aliases of the distribution plus SSH through the Windows agent
#==============================================================================
# The keys are in the ssh-agent of Windows (from KeePassXC, for example). There are
# two ways to it:
#   1. A socket in SSH_AUTH_SOCK that leads to the Windows agent: one that already
#      listens, such as that of wsl2-ssh-agent, or one that socat passes on to the
#      named pipe of the agent through npiperelay.exe. ssh, scp and sftp of Linux use it.
#   2. The Windows programs (aliases below). git always uses them through
#      GIT_SSH_COMMAND; ssh, scp and sftp only without such a socket.

if [ -r /etc/arch-release ]; then
    # shellcheck source=arch.sh
    . "${DOTFILES_DIR}/linux/os/arch.sh"
else
    # shellcheck source=ubuntu.sh
    . "${DOTFILES_DIR}/linux/os/ubuntu.sh"
fi

# Call wslpath once, not for each alias.
# shellcheck disable=SC1003  # 'C:\' is a Windows path, not an escape.
__win_c="$(wslpath 'C:\' 2>/dev/null)"
__win_c="${__win_c%/}"
__win_openssh="${__win_c}/Program Files/OpenSSH"

# npiperelay comes through winget (albertony.npiperelay, see
# windows/user.ps1) into WinGet\Packages, for the machine or the Windows
# user depending on the scope; the old path from install.ps1 comes last. Search only
# the user's own Windows profile, never C:\Users\*: otherwise another Windows user
# could put an npiperelay.exe there, which this shell would then run.
__win_userprofile() {
    local cache="${XDG_CACHE_HOME:-${HOME}/.cache}/dotfiles/win-userprofile"
    if [ -r "${cache}" ]; then
        cat "${cache}"
        return 0
    fi
    local profile
    # With its path: linux/setup/ubuntu/wsl.sh keeps the PATH of Windows out.
    profile="$("${__win_c}/Windows/System32/cmd.exe" /d /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r')"
    [ -n "${profile}" ] || return 1
    profile="$(wslpath -u "${profile}" 2>/dev/null)" || return 1
    mkdir -p "$(dirname "${cache}")" && printf '%s\n' "${profile}" > "${cache}"
    printf '%s\n' "${profile}"
}

__find_npiperelay() {
    # Otherwise zsh stops at a pattern without a match ("no matches found").
    [ -n "${ZSH_VERSION:-}" ] && setopt local_options null_glob
    local candidate win_home
    # Installed for the machine (Program Files, only admins write there).
    for candidate in \
        "${__win_c}"/Program\ Files/WinGet/Packages/albertony.npiperelay_*/npiperelay.exe \
        "${__win_c}/Program Files/npiperelay/npiperelay.exe"; do
        if [ -x "${candidate}" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    # Installed for this Windows user.
    win_home="$(__win_userprofile)" || return 1
    for candidate in "${win_home}"/AppData/Local/Microsoft/WinGet/Packages/albertony.npiperelay_*/npiperelay.exe; do
        if [ -x "${candidate}" ]; then
            printf '%s\n' "${candidate}"
            return 0
        fi
    done
    return 1
}
# Search only if no relay listens on the socket yet (it mostly runs already).
# ss also lists the sockets of other distributions, as they share the network of WSL; so
# the socket has to exist here as well.
__agent_socket=false
if [ -S "${SSH_AUTH_SOCK:-}" ] && ss -xl 2>/dev/null | grep -qF -- "${SSH_AUTH_SOCK}"; then
    __agent_socket=true
# With systemd, WSL opens a login shell of its own at the start. It has no WSL_INTEROP, and a
# relay from there could never start npiperelay.exe, but would keep the socket.
elif [ -n "${WSL_INTEROP:-}" ] && [ -n "${SSH_AUTH_SOCK:-}" ] && command -v socat >/dev/null 2>&1; then
    __npiperelay="$(__find_npiperelay || true)"
    if [ -n "${__npiperelay}" ]; then
        rm -f -- "${SSH_AUTH_SOCK}"
        (setsid socat "UNIX-LISTEN:${SSH_AUTH_SOCK},fork,umask=077" \
            "EXEC:\"${__npiperelay}\" -ei -s //./pipe/openssh-ssh-agent,nofork" &) >/dev/null 2>&1
        __agent_socket=true
    fi
fi

# With NAT, the default network of WSL, a tunnel of ssh.exe (ssh -L) listens on the localhost
# of Windows, which WSL cannot reach. So prefer the programs of Linux if they get to the keys.
if [ -x "${__win_openssh}/ssh.exe" ]; then
    for __tool in scp sftp sftp-server ssh ssh-add ssh-agent ssh-keygen ssh-keyscan ssh-pkcs11-helper ssh-shellhost ssh-sk-helper sshd; do
        case "${__tool}" in
            scp|sftp|ssh) [ "${__agent_socket}" = true ] && command -v "${__tool}" >/dev/null 2>&1 && continue ;;
        esac
        # shellcheck disable=SC2139  # The path is to be fixed when it is defined.
        [ -x "${__win_openssh}/${__tool}.exe" ] && alias "${__tool}=\"${__win_openssh}/${__tool}.exe\""
    done
    unset __tool
    export GIT_SSH_COMMAND="\"${__win_openssh}/ssh.exe\""
fi
unset -f __find_npiperelay __win_userprofile
unset __win_c __win_openssh __npiperelay __agent_socket
true
