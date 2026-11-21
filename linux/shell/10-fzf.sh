# shellcheck shell=bash
#==============================================================================
# fzf: Einstellungen und Hilfsfunktionen
#==============================================================================
# fd und bat heissen unter Debian/Ubuntu fdfind und batcat. fzf startet
# FZF_DEFAULT_COMMAND ueber `sh -c`, Aliase helfen dort nicht; deshalb der
# echte Programmname in einer Variable.
if command -v fd >/dev/null 2>&1; then
    __fd=fd
elif command -v fdfind >/dev/null 2>&1; then
    __fd=fdfind
    alias fd=fdfind
fi
if command -v bat >/dev/null 2>&1; then
    __bat=bat
elif command -v batcat >/dev/null 2>&1; then
    __bat=batcat
    alias bat=batcat
fi

__fzf_skip='.git,.git-crypt,.next,.terraform,node_modules,target'

export FZF_COMPLETION_TRIGGER='**'
export FZF_COMPLETION_OPTS='--border --info=inline --ansi'
export FZF_COMPLETION_PATH_OPTS='--walker file,dir,follow,hidden'
export FZF_COMPLETION_DIR_OPTS='--walker dir,follow,hidden'
if [ -n "${__fd:-}" ]; then
    # Eine Zeile: Zeilenumbrueche wuerden in `sh -c` zu getrennten Befehlen.
    export FZF_DEFAULT_COMMAND="${__fd} --type f --hidden --exclude .git --exclude .git-crypt --exclude .next --exclude .terraform --exclude node_modules --exclude target"
fi
export FZF_CTRL_T_OPTS="
  --walker file,follow,hidden
  --walker-skip ${__fzf_skip}
  --preview '${__bat:-cat} -n --color=always {} 2>/dev/null || cat {}'
  --bind 'ctrl-/:change-preview-window(50%|hidden|)'
  --header 'Find files (Ctrl + / to switch preview)'"
export FZF_ALT_C_OPTS="
  --walker dir,follow,hidden
  --walker-skip ${__fzf_skip}
  --preview 'tree -C {} | head -200'
  --bind 'ctrl-/:change-preview-window(50%|hidden|)'
  --header 'Find subdirectories (Ctrl + / to switch preview)'"
export FZF_CTRL_R_OPTS="
  --color header:italic
  --header 'Search history'"

# Kandidaten fuer **<Tab>: Pfade und Verzeichnisse ueber fd.
if [ -n "${__fd:-}" ]; then
    _fzf_compgen_path() {
        "${__fd}" --hidden --follow --exclude .git --exclude .git-crypt --exclude .next \
            --exclude .terraform --exclude node_modules --exclude target . "$1"
    }
    _fzf_compgen_dir() {
        "${__fd}" --type d --hidden --follow --exclude .git --exclude .git-crypt --exclude .next \
            --exclude .terraform --exclude node_modules --exclude target . "$1"
    }
fi

# Vorschau je nach Befehl bei **<Tab>.
_fzf_comprun() {
    local command=$1
    shift
    case "${command}" in
        cd)           fzf --preview 'ls -lah {} | head -100' "$@" ;;
        export|unset) fzf --preview "eval 'echo \$'{}" "$@" ;;
        ssh)          fzf --preview 'dig {}' "$@" ;;
        *)            fzf --preview "${__bat:-cat} -n --color=always -r :500 {} 2>/dev/null || head -500 {}" "$@" ;;
    esac
}

# In ein Unterverzeichnis springen (versteckte ausgenommen).
fcd() {
    local directory
    directory=$(find "${1:-.}" -path '*/.*' -prune -o -type d -print 2>/dev/null | fzf +m) && cd "${directory}" || return
}

# Dateien mit einem Suchbegriff finden und im Editor oeffnen.
fif() {
    if [ "$#" -eq 0 ]; then
        __error 'Need a string to search for!'
        return 1
    fi
    local file
    file=$(grep -rlI --exclude-dir=.git --exclude-dir=.terraform --exclude-dir=node_modules -- "$1" . \
        | fzf --preview "grep -n -C 3 -- $(printf '%q' "$1") {}") || return
    [ -n "${file}" ] && "${EDITOR:-vim}" "${file}"
}

# Umgebungsvariable auswaehlen und ihren Wert ausgeben.
fenv() {
    local line
    line=$(env | fzf) || return
    printf '%s\n' "${line#*=}"
}

# Prozesse auswaehlen und beenden (Signal als Argument, Standard 9).
fkill() {
    local pids
    pids=$(ps -ef | sed 1d | fzf -m | awk '{print $2}')
    [ -n "${pids}" ] && printf '%s\n' "${pids}" | xargs kill "-${1:-9}"
}

# SSH-Ziel aus ~/.ssh/config auswaehlen.
fssh() {
    if [ ! -f "${HOME}/.ssh/config" ]; then
        __error 'No SSH config file found'
        return 1
    fi
    local host
    host=$(grep '^Host ' "${HOME}/.ssh/config" | grep -v '[?*]' | cut -d ' ' -f 2- | tr ' ' '\n' | fzf)
    [ -n "${host}" ] && ssh "${host}"
}
