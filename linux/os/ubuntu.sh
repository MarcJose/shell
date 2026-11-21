# shellcheck shell=bash
#==============================================================================
# Ubuntu 26.04: apt (und snap, falls vorhanden)
#==============================================================================
# ${Package} ist ein dpkg-query-Feld, keine Shell-Variable.
# shellcheck disable=SC2154

alias autoremove='sudo apt autoremove --purge'
alias aptclean='sudo apt-get clean'
alias updates='apt list --upgradable 2>/dev/null'
alias update='sudo apt update && sudo apt full-upgrade; sudo apt-get -f install; { command -v snap >/dev/null 2>&1 && sudo snap refresh; true; }; sudo updatedb'
alias upgrade='update && aptclean && autoremove'
# Welche Dateien kommen aus welchem Paket (Paket apt-file)
alias whatprovides='apt-file search'
alias newconf='sudo find /etc -type f \( -name "*.dpkg-new" -o -name "*.dpkg-dist" -o -name "*.ucf-dist" \)'

alias fsearch='apt-cache search . | sort | fzf --multi --preview "apt-cache show {1}" | cut -d " " -f 1'
alias finstall='apt-cache search . | sort | fzf --multi --preview "apt-cache show {1}" | cut -d " " -f 1 | xargs -ro sudo apt install'
alias fremove='dpkg-query -W -f="\${Package}\n" | fzf --multi --preview "apt-cache show {}" | xargs -ro sudo apt remove'
alias funinstall='dpkg-query -W -f="\${Package}\n" | fzf --multi --preview "apt-cache show {}" | xargs -ro sudo apt purge'
true
