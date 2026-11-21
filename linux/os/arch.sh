# shellcheck shell=bash
#==============================================================================
# Arch Linux: pacman, AUR, Mirrors
#==============================================================================

alias autoremove='pacman -Qdtq | sudo pacman -Rns -'
alias pacclean='sudo paccache -rk 2'
alias updates='checkupdates 2>/dev/null || pacman -Qu'
# Laendercode ueber HTTPS ermitteln, sonst Deutschland.
alias mirror-update='sudo reflector --latest 5 --country "$(curl -fsS --max-time 3 https://ipapi.co/country_code 2>/dev/null || echo DE)" --age 12 --protocol https --sort rate --threads "$(nproc)" --save /etc/pacman.d/mirrorlist'
alias update='sudo pacman -Syu && { command -v yay >/dev/null 2>&1 && yay -Sua; true; } && sudo updatedb && sudo pkgfile --update'
alias upgrade='mirror-update && update && pacclean && autoremove'
# Neue und gesicherte Konfigurationsdateien nach Updates
alias newconf='sudo find /etc -type f \( -name "*.pacnew" -o -name "*.pacsave" \)'
alias whatprovides='pkgfile --search'
alias build='namcap PKGBUILD && makepkg --printsrcinfo > .SRCINFO && makepkg -si'

alias fsearch='sudo pacman -Fy; pacman -Slq | fzf --multi --preview "pacman -Si {}; pacman -Fl {} | awk '\''{print \$2}'\''"'
alias finstall='sudo pacman -Fy; pacman -Slq | fzf --multi --preview "pacman -Si {}; pacman -Fl {} | awk '\''{print \$2}'\''" | xargs -ro sudo pacman -S'
alias fremove='pacman -Qq | fzf --multi --preview "pacman -Qi {}" | xargs -ro sudo pacman -Rns'
alias funinstall='fremove'

# LibreOffice mit der System-Freetype starten (alter Darstellungsfehler).
alias libreoffice='LD_PRELOAD=/usr/lib/libfreetype.so libreoffice'

# thefuck: nur unter Arch, dort ist das Paket fuer aktuelles Python gepatcht.
command -v thefuck >/dev/null 2>&1 && eval "$(thefuck --alias dammit)"
true
