# shellcheck shell=bash
#==============================================================================
# Ubuntu 26.04: apt (and snap, if installed)
#==============================================================================
# ${Package} is a field of dpkg-query, not a shell variable.
# shellcheck disable=SC2154

alias autoremove='sudo apt autoremove --purge'
alias aptclean='sudo apt-get clean'
alias updates='apt list --upgradable 2>/dev/null'
alias update='sudo apt update && sudo apt full-upgrade; sudo apt-get -f install; { command -v snap >/dev/null 2>&1 && sudo snap refresh; true; }; sudo updatedb'
alias upgrade='update && aptclean && autoremove'
# Which files belong to which package (package apt-file)
alias whatprovides='apt-file search'
alias newconf='sudo find /etc -type f \( -name "*.dpkg-new" -o -name "*.dpkg-dist" -o -name "*.ucf-dist" \)'

alias fsearch='apt-cache search . | sort | fzf --multi --preview "apt-cache show {1}" | cut -d " " -f 1'
alias finstall='apt-cache search . | sort | fzf --multi --preview "apt-cache show {1}" | cut -d " " -f 1 | xargs -ro sudo apt install'
alias fremove='dpkg-query -W -f="\${Package}\n" | fzf --multi --preview "apt-cache show {}" | xargs -ro sudo apt remove'
alias funinstall='dpkg-query -W -f="\${Package}\n" | fzf --multi --preview "apt-cache show {}" | xargs -ro sudo apt purge'

command -v thefuck >/dev/null 2>&1 && eval "$(thefuck --alias dammit)"
true
