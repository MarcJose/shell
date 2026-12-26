#==============================================================================
# Switches old installations (becomes their ~/.zshrc once)
#==============================================================================
# Earlier versions copied <os>/.zshrc from main to ~ on every boot. These three
# paths are now links to this file. The next terminal clones the repository,
# changes to the newest signed release, links the new files and restarts zsh.
#
# If that fails (no network, no release yet), the shell goes on with the old
# ~/.profile and the next one tries again.
# <os>/.profile is missing on purpose: that way the old one stays as the fallback.
#------------------------------------------------------------------------------

# Does ~/.zshrc already lead to the new one? Not any link will do, as some people
# manage their dotfiles with links themselves.
__dotfiles_migrated() {
    [[ -L "${HOME}/.zshrc" && "${${:-${HOME}/.zshrc}:A}" == */linux/zshrc ]]
}

__dotfiles_migrate() {
    emulate -L zsh
    local repo=https://github.com/MarcJose/shell.git
    local dir="${XDG_DATA_HOME:-${HOME}/.local/share}/dotfiles"
    local state="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
    local log="${state}/migrate.log" cmd lock
    # Exists only while a clone made by this function is not verified yet. Outside the
    # clone, so that a half deleted one never passes for the user's own.
    local marker="${state}/migration-unverified"

    for cmd in git gpg flock timeout; do
        if (( ! ${+commands[${cmd}]} )); then
            print -r -- "[dotfiles] Cannot switch to the new version, missing: ${cmd}"
            return 1
        fi
    done
    mkdir -p -- "${state}" "${dir:h}" || return 1
    exec {lock}> "${state}/migrate.lock" || return 1
    # Another terminal is switching right now; then go on with its result.
    if ! flock -w 120 ${lock}; then
        exec {lock}>&-
        return 1
    fi

    {
        # Done while this shell was waiting.
        __dotfiles_migrated && return 0

        if [[ -e "${marker}" ]]; then
            rm -rf -- "${dir}" && rm -f -- "${marker}" || return 1
        fi
        if [[ -e "${dir}" ]]; then
            # The user's own clone: only link it, the branch and changes stay.
            if [[ ! -x "${dir}/linux/install.sh" ]]; then
                print -r -- "[dotfiles] Cannot switch to the new version: ${dir} is not a clone of this repository."
                return 1
            fi
            "${dir}/linux/install.sh" --quiet > "${log}" 2>&1 {lock}>&-
        else
            print -r -- '[dotfiles] Switching to the new version, once ...'
            rm -rf -- "${dir}.new"
            GIT_TERMINAL_PROMPT=0 timeout 120 git clone --quiet "${repo}" "${dir}.new" > "${log}" 2>&1 {lock}>&- \
                && touch -- "${marker}" \
                && mv -- "${dir}.new" "${dir}" \
                && "${dir}/linux/update.sh" --first >> "${log}" 2>&1 {lock}>&-
            # update.sh links only after a valid signature, so the link is the proof.
            # Without a network or release it also ends with 0. The clone would then stay
            # unverified on the branch, so it has to go again.
            if __dotfiles_migrated; then
                rm -f -- "${marker}"
            else
                rm -rf -- "${dir}.new"
                if [[ -e "${marker}" ]]; then
                    rm -rf -- "${dir}" && rm -f -- "${marker}"
                fi
            fi
        fi

        if ! __dotfiles_migrated; then
            print -r -- "[dotfiles] Switch postponed, the next shell tries again (${log})."
            return 1
        fi
        print -r -- "[dotfiles] Done. Old files: ${state}/backup/"
    } always {
        exec {lock}>&-
    }
}

# In a real terminal only: editors start "zsh -ic <command>", where output and the
# restart would get in the way.
if [[ -o interactive && -z "${ZSH_EXECUTION_STRING:-}" && -t 0 && -t 1 ]] && __dotfiles_migrate; then
    if [[ -o login ]]; then exec zsh -l; else exec zsh; fi
fi
unfunction __dotfiles_migrate

#------------------------------------------------------------------------------
# Fallback: the old environment with a plain prompt
#------------------------------------------------------------------------------
[[ -r "${HOME}/.profile" ]] && . "${HOME}/.profile"
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-${HOME}/.cache}/zcompdump-migrate"
bindkey -e
HISTSIZE=100000 SAVEHIST=100000
setopt share_history extended_history hist_ignore_dups hist_ignore_space interactive_comments
PROMPT='%F{green}%n@%m%f %F{blue}%~%f %# '
[[ -r "${HOME}/.zshrc.local" ]] && . "${HOME}/.zshrc.local"
# This way the old updater also fetches a corrected version of this file. Never copy
# through a link, which already leads into the new clone.
if ! __dotfiles_migrated && (( ${+functions[update_dotfiles]} )); then
    update_dotfiles
fi
unfunction __dotfiles_migrated
true
