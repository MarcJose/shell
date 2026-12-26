# shellcheck shell=bash
#==============================================================================
# fzf: settings and helper functions
#==============================================================================
# fd and bat are called fdfind and batcat on Debian/Ubuntu. fzf starts
# FZF_DEFAULT_COMMAND through `sh -c`, where aliases do not help; so the real program
# name is in a variable.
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
    # One line: line breaks would become separate commands in `sh -c`.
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

# Candidates for **<Tab>: paths and directories through fd.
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

# Preview for each command with **<Tab>.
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

# Jump into a subdirectory (without hidden ones).
fcd() {
    local directory
    directory=$(find "${1:-.}" -path '*/.*' -prune -o -type d -print 2>/dev/null | fzf +m) && cd "${directory}" || return
}

# Find files with a search term and open them in the editor.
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

# Choose an environment variable and print its value.
fenv() {
    local line
    line=$(env | fzf) || return
    printf '%s\n' "${line#*=}"
}

# Choose processes and end them (signal as the argument, 9 by default).
fkill() {
    local pids
    pids=$(ps -ef | sed 1d | fzf -m | awk '{print $2}')
    [ -n "${pids}" ] && printf '%s\n' "${pids}" | xargs kill "-${1:-9}"
}

# Choose an SSH target from ~/.ssh/config.
fssh() {
    if [ ! -f "${HOME}/.ssh/config" ]; then
        __error 'No SSH config file found'
        return 1
    fi
    local host
    host=$(grep '^Host ' "${HOME}/.ssh/config" | grep -v '[?*]' | cut -d ' ' -f 2- | tr ' ' '\n' | fzf)
    [ -n "${host}" ] && ssh "${host}"
}
