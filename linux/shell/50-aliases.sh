# shellcheck shell=bash
#==============================================================================
# Gemeinsame Aliase (Paketverwaltung steht in linux/os/<os>.sh)
#==============================================================================
# Aliase enthalten Variablen, die erst beim Aufruf existieren (Schleifen,
# awk, temp). XDG-Pfade sollen ebenfalls erst beim Aufruf expandieren.
# shellcheck disable=SC2154

#------------------------------------------------------------------------------
# Programme ohne XDG-Unterstuetzung umlenken
#------------------------------------------------------------------------------
# Nicht mehr noetig und daher entfernt: npm, gpg/gpg2, screen, tmux (lesen
# NPM_CONFIG_USERCONFIG, GNUPGHOME, SCREENRC bzw. ~/.config/tmux selbst),
# vim/nvim (vim liest ~/.config/vim seit 9.1), code/vscodium (VSCODE_PORTABLE
# legt die Erweiterungen schon passend ab; unter WSL ist `code` der Windows-
# Wrapper) und cargo (CARGO_HOME genuegt).
alias abook='abook --config "${XDG_CONFIG_HOME}/abook/abookrc" --datafile "${XDG_DATA_HOME}/abook/addressbook"'
alias alpine='alpine -p "${XDG_CONFIG_HOME}/alpine/pinerc"'
alias arduino-cli='arduino-cli --config-file "${XDG_CONFIG_HOME}/arduino15/arduino-cli.yaml"'
alias bashdb='bashdb -x "${XDG_CONFIG_HOME}/bashdb/bashdbinit"'
alias claws-mail='claws-mail --alternate-config-dir "${XDG_DATA_HOME}/claws-mail"'
alias conky='conky --config="${XDG_CONFIG_HOME}/conky/conkyrc"'
alias cssh='cssh --config-file "${XDG_CONFIG_HOME}/clusterssh/config"'
alias dosbox='dosbox -conf "${XDG_CONFIG_HOME}/dosbox/dosbox.conf"'
alias emcc='emcc --em-config "${XDG_CONFIG_HOME}/emscripten/config" --em-cache "${XDG_CACHE_HOME}/emscripten/cache"'
alias getmail='getmail --rcfile="${XDG_CONFIG_HOME}/getmail/getmailrc" --getmaildir="${XDG_DATA_HOME}/getmail"'
alias info='info --init-file "${XDG_CONFIG_HOME}/infokey"'
alias irssi='irssi --config="${XDG_CONFIG_HOME}/irssi/config" --home="${XDG_DATA_HOME}/irssi"'
alias keychain='keychain --absolute --dir "${XDG_RUNTIME_DIR}/keychain"'
alias ledger='ledger --init-file "${XDG_CONFIG_HOME}/ledgerrc"'
alias ltrace='ltrace -F "${XDG_CONFIG_HOME}/ltrace/ltrace.conf"'
alias mbsync='mbsync -c "${XDG_CONFIG_HOME}/isync/mbsyncrc"'
alias mitmproxy='mitmproxy --set confdir="${XDG_CONFIG_HOME}/mitmproxy"'
alias mitmweb='mitmweb --set confdir="${XDG_CONFIG_HOME}/mitmproxy"'
alias mocp='mocp -M "${XDG_CONFIG_HOME}/moc" -O MOCDir="${XDG_CONFIG_HOME}/moc"'
alias monerod='monerod --data-dir "${XDG_DATA_HOME}/bitmonero"'
alias mplayer='mplayer -config "${XDG_CONFIG_HOME}/mplayer/config"'
alias mvn='mvn -gs "${XDG_CONFIG_HOME}/maven/settings.xml"'
alias mysql-workbench='mysql-workbench --configdir="${XDG_DATA_HOME}/mysql/workbench"'
alias ncmpc='ncmpc -f "${XDG_CONFIG_HOME}/ncmpc/config"'
alias netbeans='netbeans --userdir "${XDG_CONFIG_HOME}/netbeans"'
alias nvidia-settings='nvidia-settings --config="${XDG_CONFIG_HOME}/nvidia/settings"'
alias petite='petite --eehistory "${XDG_DATA_HOME}/chezscheme/history"'
alias pidgin='pidgin --config="${XDG_DATA_HOME}/purple"'
alias sbt='sbt -ivy "${XDG_DATA_HOME}/ivy2" -sbt-dir "${XDG_DATA_HOME}/sbt"'
alias svn='svn --config-dir "${XDG_CONFIG_HOME}/subversion"'
alias tiptop='tiptop -W "${XDG_CONFIG_HOME}/tiptop"'
alias units='units --history "${XDG_CACHE_HOME}/units_history"'
alias vale='vale --config "${XDG_CONFIG_HOME}/vale/config.ini"'
alias wget='wget --quiet --hsts-file="${XDG_CACHE_HOME}/wget-hsts" --continue --show-progress'
alias x2goclient='x2goclient --home="${XDG_CONFIG_HOME}"'
alias xbindkeys='xbindkeys -f "${XDG_CONFIG_HOME}/xbindkeys/config"'
alias xrdb='xrdb -load "${XDG_CONFIG_HOME}/X11/xresources"'
alias yarn='yarn --use-yarnrc "${XDG_CONFIG_HOME}/yarn/config"'

#------------------------------------------------------------------------------
# Navigation
#------------------------------------------------------------------------------
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias ......='cd ../../../../..'
alias .......='cd ../../../../../..'

#------------------------------------------------------------------------------
# Dateien
#------------------------------------------------------------------------------
# Papierkorb statt endgueltig loeschen, aber nur, wenn trash-cli da ist.
command -v trash-put >/dev/null 2>&1 && alias rm='trash-put'
alias trash-empty='trash-empty; sudo trash-empty'
alias mkdir='mkdir -vp'
alias ls='ls --color=auto'
alias lsa='ls -lah --color=auto'
alias lsc='ls -lahtr --color=auto --time=birth'
alias lsh='ls -lah --color=auto --group-directories-first'
alias lsm='ls -lahtr --color=auto --time=ctime'
alias lss='find . -type f -exec du -hsx {} + | sort -rh'
alias size='du -sch 2>/dev/null'
alias backup='rsync -vcrlptgoDHEAXh --progress --stats'
alias backup-dry='rsync -vcrlptgoDHEAXh --progress --stats --dry-run'
alias copy='rsync -vcrlptgoDHEAXh --progress --stats'
alias copy-dry='rsync -vcrlptgoDHEAXh --progress --stats --dry-run'

#------------------------------------------------------------------------------
# Suchen und Vergleichen
#------------------------------------------------------------------------------
alias grep='grep --color=auto'
alias todo='grep --recursive --line-number --extended-regexp "todo|\s+fix(me)\s+?"'
alias duplicates='rmlint -g'
alias cdiff='colordiff -ry --suppress-common-lines'
# Nur Farbe: `diff -u` und Patches muessen weiter funktionieren. Die
# Nebeneinander-Ansicht gibt es als diffy.
alias diff='diff --color=auto'
alias diffy='diff --color=auto --suppress-common-lines -y'

#------------------------------------------------------------------------------
# Git und Entwicklung
#------------------------------------------------------------------------------
alias g='git'
alias gcheckout='git branch --format="%(refname:short)" | fzf | xargs -r git switch'
alias glog='git log --oneline | fzf --preview "git show --color=always {1}"'
alias gource='gource -s 1 --key -a 1 --user-image-dir "$(git rev-parse --show-toplevel)/.git/avatar"'
alias k='kubectl'
alias kx='kubectx'

#------------------------------------------------------------------------------
# System und Wartung
#------------------------------------------------------------------------------
alias cleanphp='sudo find /var/lib/php/ -type f -name "sess_*" -amin +4320 -delete'
alias clearlog='sudo journalctl --vacuum-size=1B'
alias error='journalctl --no-hostname -q -p 4'
alias error-today='journalctl --no-hostname -q -p 4 -b'
alias running-services='systemctl list-units --type=service --state=running'
alias space='df -h --print-type --exclude-type=efivarfs --exclude-type=fuse.sshfs --exclude-type=tmpfs --exclude-type=devtmpfs'
alias temperature="sensors | grep -E \"(Package|Tctl)\" | sed -e 's/\+//g' -e 's/\..*/\°C/g' | awk '{if (\$1 == \"Tctl:\") print \"CPU: \" \$2; else print \"CPU: \" \$4}'; nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 | { read temp; if [ -n \"\$temp\" ]; then echo \"GPU: \${temp}°C\"; else sensors | grep \"edge:\" | head -1 | sed -e 's/\+//g' -e 's/\..*/\°C/g' | awk '{print \"GPU: \" \$2}'; fi; }"
alias iotop='sudo iotop -oP'
alias iftop='sudo iftop -m 1024K -i "$(ip route show default | awk "{print \$5; exit}")"'
alias whoisusingmyswap="smem --columns='pid user command swap' --sort=swap --reverse | awk '\$NF != \"0\" {print}'"
alias freemem='printf "Clearing PageCache, dentries and inodes:\n"; sudo sync; echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null; printf "Clearing swap\n"; sudo swapoff -a && sudo swapon -a'
alias watch='watch '

#------------------------------------------------------------------------------
# Netzwerk und Sicherheit
#------------------------------------------------------------------------------
alias ip='ip -color=auto'
# Oeffentliche IP nur auf Abruf und ueber HTTPS.
alias myip='curl -fsS https://icanhazip.com || echo "Could not retrieve IP. Are you connected to the internet?"'
alias connections='sudo ss --tcp --udp --all --numeric --processes'
alias ports="sudo ss -tulpn | sed -E 's/users:\(\(\"([^\"]+)\".*/\1/' | column -t"
alias logins='sudo journalctl -q --no-pager -o cat _COMM=sshd _COMM=sshd-session _COMM=login _COMM=sudo 2>/dev/null | grep -oE "opened for user [^ (]+" | sort | uniq -c | sort -rn'
alias fail2ban-log='sudo grep "Ban " /var/log/fail2ban.log | sort | logresolve | uniq -c | sort -n'
alias check-security='sudo rkhunter --update >/dev/null; sudo rkhunter --propupd >/dev/null && sudo rkhunter -c --rwo --sk; sudo lynis audit system --forensics --pentest; sudo clamdscan -mz /boot /etc /home /opt /root /srv /tmp /usr /var'
alias scan='clamdscan --fdpass -m -i --quiet /'
alias full-scan='sudo nmap -p 1-65535 -sT -sU -A -sV'
alias quick-scan='sudo nmap -p 1-65535 -sT -sU'
alias vuln-scan='sudo nmap -p 1-65535 -sT -sU -Pn -sV --script vuln,http-malware-host'

#------------------------------------------------------------------------------
# Medien
#------------------------------------------------------------------------------
alias nv-mov-compress='for mov in *.mp4; do ffmpeg -hide_banner -loglevel warning -i "${mov}" -preset slow -c:v h264_nvenc -b:v 2M -c:a aac -b:a 128k "${mov%.mp4}_compr.mp4" || rm -f "${mov%.mp4}_compr.mp4"; done'
alias amd-mov-compress='for mov in *.mp4; do ffmpeg -hide_banner -loglevel warning -vaapi_device /dev/dri/renderD128 -i "${mov}" -vf "format=nv12,hwupload" -c:v hevc_vaapi -b:v 2M -c:a aac -b:a 128k "${mov%.mp4}_compr.mp4" || rm -f "${mov%.mp4}_compr.mp4"; done'
# youtube-dl ist tot; yt-dlp ist der gepflegte Nachfolger.
alias yt-dl='yt-dlp --quiet --geo-bypass --yes-playlist --no-overwrites --continue --audio-quality 0 --embed-thumbnail --embed-metadata'

#------------------------------------------------------------------------------
# GPG
#------------------------------------------------------------------------------
alias gpg-create='gpg --full-generate-key --expert'
alias gpg-download='gpg --keyserver hkps://keys.openpgp.org --receive-keys'
alias gpg-edit='gpg --edit-key'
alias gpg-export='gpg --export -a'
alias gpg-export-revocation='gpg --gen-revoke -a'
alias gpg-export-secret='gpg --export-secret-keys -a'
alias gpg-import='gpg --import'
alias gpg-list='gpg --list-keys'
alias gpg-list-secret='gpg --list-secret-keys'
alias gpg-publish='__gpg_upload'
alias gpg-refresh='gpg --refresh-keys'
alias gpg-search='gpg --search-keys'
alias gpg-upload='gpg --send-keys'

#------------------------------------------------------------------------------
# fzf
#------------------------------------------------------------------------------
alias bf='${__bat:-cat} "$(fzf)"'
alias baf='fzf --preview "${__bat:-cat} --style=numbers --color=always {} 2>/dev/null || cat {}"'
alias fvi='vi "$(fzf)"'
alias fvim='vim "$(fzf)"'
alias fnano='nano "$(fzf)"'
alias fedit='${EDITOR:-vim} "$(fzf)"'
alias fopen='xdg-open "$(fzf)"'
alias fhistory='fc -ln 1 | fzf --tac --no-sort'
