# shellcheck shell=bash
#==============================================================================
# Farben und Meldungsfunktionen fuer die interaktive Shell
#==============================================================================
# Nicht exportiert: Kindprozesse brauchen die Escape-Sequenzen nicht.
# Nicht alle werden hier benutzt; ~/.zshrc.local und eigene Funktionen
# duerfen sie verwenden.
# shellcheck disable=SC2034

HIDDEN=$'\e[8m'
INVERT=$'\e[7m'
UNDERLINED=$'\e[4m'
DIM=$'\e[2m'
BOLD=$'\e[1m'
FG_BLACK=$'\e[30m'
FG_RED=$'\e[31m'
FG_GREEN=$'\e[32m'
FG_YELLOW=$'\e[33m'
FG_BLUE=$'\e[34m'
FG_MAGENTA=$'\e[35m'
FG_CYAN=$'\e[36m'
FG_LIGHTGREY=$'\e[37m'
FG_GREY=$'\e[90m'
FG_LIGHTRED=$'\e[91m'
FG_LIGHTGREEN=$'\e[92m'
FG_LIGHTYELLOW=$'\e[93m'
FG_LIGHTBLUE=$'\e[94m'
FG_LIGHTMAGENTA=$'\e[95m'
FG_LIGHTCYAN=$'\e[96m'
FG_WHITE=$'\e[97m'
BG_BLACK=$'\e[40m'
BG_RED=$'\e[41m'
BG_GREEN=$'\e[42m'
BG_YELLOW=$'\e[43m'
BG_BLUE=$'\e[44m'
BG_MAGENTA=$'\e[45m'
BG_CYAN=$'\e[46m'
BG_LIGHTGREY=$'\e[47m'
BG_GREY=$'\e[100m'
BG_LIGHTRED=$'\e[101m'
BG_LIGHTGREEN=$'\e[102m'
BG_LIGHTYELLOW=$'\e[103m'
BG_LIGHTBLUE=$'\e[104m'
BG_LIGHTMAGENTA=$'\e[105m'
BG_LIGHTCYAN=$'\e[106m'
BG_WHITE=$'\e[107m'
ENDENC=$'\e[0m'

__error()   { printf '%s[ERROR]: %s%s\n' "${FG_RED}" "$*" "${ENDENC}" >&2; }
__warning() { printf '%s[WARN]: %s%s\n' "${FG_YELLOW}" "$*" "${ENDENC}" >&2; }
__info()    { printf '%s[INFO]: %s%s\n' "${FG_WHITE}" "$*" "${ENDENC}"; }
__debug()   { printf '%s[DEBUG]: %s%s\n' "${FG_GREY}" "$*" "${ENDENC}"; }

# Ja/Nein-Frage; Rueckgabe 0 nur bei y/Y (oder j/J).
__confirm() {
    local answer
    printf '%s [y/N] ' "$1"
    read -r answer
    [[ "${answer}" == [yYjJ] ]]
}
