# shellcheck shell=bash
#==============================================================================
# Arch Linux: pacman, AUR, Mirrors
#==============================================================================

alias autoremove='pacman -Qdtq | sudo pacman -Rns -'
alias pacclean='sudo paccache -rk 2'
alias updates='checkupdates 2>/dev/null || pacman -Qu'
# Find out the country code over HTTPS, otherwise Germany.
alias mirror-update='sudo reflector --latest 5 --country "$(curl -fsS --max-time 3 https://ipapi.co/country_code 2>/dev/null || echo DE)" --age 12 --protocol https --sort rate --threads "$(nproc)" --save /etc/pacman.d/mirrorlist'
# A fresh system has only some of these programs, above all in WSL; skip what is missing.
# --devel: also packages that end in -git, whose version in the AUR rarely changes. For those installed
# without yay, run once: yay -Y --gendb
alias update='sudo pacman -Syu && { command -v yay >/dev/null 2>&1 && yay -Sua --devel; command -v updatedb >/dev/null 2>&1 && sudo updatedb; command -v pkgfile >/dev/null 2>&1 && sudo pkgfile --update; true; }'
alias upgrade='{ ! command -v reflector >/dev/null 2>&1 || mirror-update; } && update && { ! command -v paccache >/dev/null 2>&1 || pacclean; } && autoremove'
# New and saved configuration files after updates
alias newconf='sudo find /etc -type f \( -name "*.pacnew" -o -name "*.pacsave" \)'
alias whatprovides='pkgfile --search'
alias build='namcap PKGBUILD && makepkg --printsrcinfo > .SRCINFO && makepkg -si'

alias fsearch='sudo pacman -Fy; pacman -Slq | fzf --multi --preview "pacman -Si {}; pacman -Fl {} | awk '\''{print \$2}'\''"'
alias finstall='sudo pacman -Fy; pacman -Slq | fzf --multi --preview "pacman -Si {}; pacman -Fl {} | awk '\''{print \$2}'\''" | xargs -ro sudo pacman -S'
alias fremove='pacman -Qq | fzf --multi --preview "pacman -Qi {}" | xargs -ro sudo pacman -Rns'
alias funinstall='fremove'

# Start LibreOffice with the system's Freetype (old rendering bug).
alias libreoffice='LD_PRELOAD=/usr/lib/libfreetype.so libreoffice'

# thefuck: only on Arch, where the package is patched for a current Python.
command -v thefuck >/dev/null 2>&1 && eval "$(thefuck --alias dammit)"
true
