#==============================================================================
# Umstellung alter Installationen (wird dort einmalig zur ~/.zshrc)
#==============================================================================
# Fruehere Versionen kopierten bei jedem Boot <os>/.zshrc aus main nach ~.
# Unter diesen drei Pfaden liegt jetzt ein Link auf diese Datei. Beim naechsten
# Oeffnen eines Terminals klont sie das Repository, wechselt auf das neueste
# signierte Release, verlinkt die neuen Dateien und startet zsh neu.
#
# Klappt das nicht (kein Netz, noch kein Release), laeuft die Shell mit der
# alten ~/.profile weiter und die naechste versucht es erneut.
# <os>/.profile gibt es absichtlich nicht: Die alte bleibt so als Rueckfall da.
#------------------------------------------------------------------------------

# Zeigt ~/.zshrc schon auf die neue? Ein beliebiger Link reicht nicht, manche
# verwalten ihre Dotfiles selbst mit Links.
__dotfiles_migrated() {
    [[ -L "${HOME}/.zshrc" && "${${:-${HOME}/.zshrc}:A}" == */linux/zshrc ]]
}

__dotfiles_migrate() {
    emulate -L zsh
    local repo=https://github.com/MarcJose/shell.git
    local dir="${XDG_DATA_HOME:-${HOME}/.local/share}/dotfiles"
    local state="${XDG_STATE_HOME:-${HOME}/.local/state}/dotfiles"
    local log="${state}/migrate.log" cmd lock
    # Gibt es nur, solange ein Klon von dieser Funktion noch ungeprueft ist. Liegt
    # ausserhalb, damit ein halb geloeschter Klon nie als eigener des Benutzers gilt.
    local marker="${state}/migration-unverified"

    for cmd in git gpg flock timeout; do
        if (( ! ${+commands[${cmd}]} )); then
            print -r -- "[dotfiles] Umstellung nicht moeglich, es fehlt: ${cmd}"
            return 1
        fi
    done
    mkdir -p -- "${state}" "${dir:h}" || return 1
    exec {lock}> "${state}/migrate.lock" || return 1
    # Ein anderes Terminal stellt gerade um; dann mit dem Ergebnis weitermachen.
    if ! flock -w 120 ${lock}; then
        exec {lock}>&-
        return 1
    fi

    {
        # Schon erledigt, waehrend diese Shell gewartet hat.
        __dotfiles_migrated && return 0

        if [[ -e "${marker}" ]]; then
            rm -rf -- "${dir}" && rm -f -- "${marker}" || return 1
        fi
        if [[ -e "${dir}" ]]; then
            # Eigener Klon: nur verlinken, Branch und Aenderungen bleiben.
            if [[ ! -x "${dir}/linux/install.sh" ]]; then
                print -r -- "[dotfiles] Umstellung nicht moeglich: ${dir} ist kein Klon dieses Repositorys."
                return 1
            fi
            "${dir}/linux/install.sh" --quiet > "${log}" 2>&1 {lock}>&-
        else
            print -r -- '[dotfiles] Einmalige Umstellung auf die neue Version ...'
            rm -rf -- "${dir}.new"
            GIT_TERMINAL_PROMPT=0 timeout 120 git clone --quiet "${repo}" "${dir}.new" > "${log}" 2>&1 {lock}>&- \
                && touch -- "${marker}" \
                && mv -- "${dir}.new" "${dir}" \
                && "${dir}/linux/update.sh" --first >> "${log}" 2>&1 {lock}>&-
            # update.sh verlinkt erst nach gepruefter Signatur, der Link ist also der
            # Nachweis. Ohne Netz oder Release endet es ebenfalls mit 0, der Klon
            # bliebe dann ungeprueft auf dem Branch und muss wieder weg.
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
            print -r -- "[dotfiles] Umstellung verschoben, die naechste Shell versucht es erneut (${log})."
            return 1
        fi
        print -r -- "[dotfiles] Umgestellt. Alte Dateien: ${state}/backup/"
    } always {
        exec {lock}>&-
    }
}

# Nur in einem echten Terminal: Editoren starten "zsh -ic <Befehl>", da wuerden
# Ausgaben und der Neustart stoeren.
if [[ -o interactive && -z "${ZSH_EXECUTION_STRING:-}" && -t 0 && -t 1 ]] && __dotfiles_migrate; then
    if [[ -o login ]]; then exec zsh -l; else exec zsh; fi
fi
unfunction __dotfiles_migrate

#------------------------------------------------------------------------------
# Rueckfall: alte Umgebung mit schlichtem Prompt
#------------------------------------------------------------------------------
[[ -r "${HOME}/.profile" ]] && . "${HOME}/.profile"
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-${HOME}/.cache}/zcompdump-migrate"
bindkey -e
HISTSIZE=100000 SAVEHIST=100000
setopt share_history extended_history hist_ignore_dups hist_ignore_space interactive_comments
PROMPT='%F{green}%n@%m%f %F{blue}%~%f %# '
[[ -r "${HOME}/.zshrc.local" ]] && . "${HOME}/.zshrc.local"
# Der alte Updater holt so auch eine korrigierte Fassung dieser Datei. Nie durch
# einen Link hindurch kopieren, der zeigt schon in den neuen Klon.
if ! __dotfiles_migrated && (( ${+functions[update_dotfiles]} )); then
    update_dotfiles
fi
unfunction __dotfiles_migrated
true
