# shellcheck shell=bash
# Web-Stack: nginx, PHP-FPM, MariaDB, phpMyAdmin (nur fuer localhost)
#------------------------------------------------------------------------------
# PHP-Erweiterungen. Seit PHP 8.4 nicht mehr im Kern bzw. kein Paket:
# imap, pspell, xmlrpc; json ist eingebaut.
php_extensions=(apcu bcmath bz2 cgi cli common curl fpm gd gmp imagick intl ldap mbstring
                memcached mysql odbc phpdbg readline redis snmp soap sqlite3 sybase tidy xml zip)

# php-fpm zuerst: phpMyAdmin haengt von "libapache2-mod-php | php-fpm" ab und
# wuerde sonst Apache mitziehen.
apt_install_available nginx mariadb-server "${php_extensions[@]/#/php-}"
# Keinen Webserver automatisch konfigurieren (nginx richten wir selbst ein);
# die Datenbank fuer phpMyAdmin per dbconfig anlegen.
printf '%s\n' \
    'phpmyadmin phpmyadmin/reconfigure-webserver multiselect' \
    'phpmyadmin phpmyadmin/dbconfig-install boolean true' \
    | sudo debconf-set-selections
apt_install_available phpmyadmin
unset php_extensions

php_version="$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;')"
php_socket="/run/php/php${php_version}-fpm.sock"
info "PHP ${php_version}"

#--- PHP ------------------------------------------------------------------------
php_changed=false
for sapi in fpm cli; do
    if [[ -d "/etc/php/${php_version}/${sapi}/conf.d" ]]; then
        install_file php/99-dev.ini "/etc/php/${php_version}/${sapi}/conf.d/99-dev.ini"
        [[ "${FILE_CHANGED}" == true ]] && php_changed=true
    fi
done
unset sapi

#--- nginx ----------------------------------------------------------------------
sudo install -d -o www-data -g www-data -m 0755 /var/cache/nginx/proxy_cache /var/cache/nginx/proxy_temp
install_file nginx/nginx.conf /etc/nginx/nginx.conf
nginx_changed="${FILE_CHANGED}"
sed "s#@PHP_FPM_SOCKET@#${php_socket}#" "${SETUP_FILES}/nginx/default.conf" \
    | write_file /etc/nginx/sites-available/default
[[ "${FILE_CHANGED}" == true ]] && nginx_changed=true

# Startseite: phpinfo() (nur ueber localhost erreichbar).
sudo rm -f /var/www/html/index.html /var/www/html/index.nginx-debian.html
printf '<?php\nphpinfo();\n' | write_file /var/www/html/index.php 0644 "${SETUP_USER}:www-data"
[[ -e /var/www/html/phpmyadmin ]] || sudo ln -s /usr/share/phpmyadmin /var/www/html/phpmyadmin

# /var/www/html gehoert dem Benutzer (Entwicklung), nginx liest ueber die Gruppe.
sudo chown -R "${SETUP_USER}:www-data" /var/www/html
sudo find /var/www/html -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
# phpMyAdmin bleibt beim Paket (root). Das alte Setup gab es dem Benutzer;
# dann haette PHP-FPM vom Benutzer aenderbaren Code ausgefuehrt.
if [[ "$(stat -c %U /usr/share/phpmyadmin 2>/dev/null)" != root ]] && [[ -d /usr/share/phpmyadmin ]]; then
    sudo chown -R root:root /usr/share/phpmyadmin
    sudo chmod -R u=rwX,go=rX /usr/share/phpmyadmin
    info 'phpMyAdmin-Dateien wieder root zugeordnet.'
fi

sudo nginx -t -q || die 'nginx-Konfiguration ungueltig (siehe oben).'

# Gibt Listener auf Port 80 aus, die nicht nur auf Loopback lauschen.
port80_public() {
    ss -Hltn 'sport = :80' | awk '$4 !~ /^(127\.|\[::1\])/ { print $4 }'
}

#--- Dienste --------------------------------------------------------------------
if have_systemd; then
    sudo systemctl enable --now nginx.service mariadb.service "php${php_version}-fpm.service" >/dev/null
    [[ "${php_changed}" == true ]] && sudo systemctl restart "php${php_version}-fpm.service"
    # restart statt reload: Nach der Installation lauscht nginx mit der Seite von
    # Ubuntu auf 0.0.0.0:80. Ein reload kann 127.0.0.1:80 daneben nicht binden,
    # scheitert still und laesst den Port im ganzen Netz offen.
    # Auch ohne neue Dateien pruefen, falls ein frueherer Lauf vorher abbrach.
    if [[ "${nginx_changed}" == true || -n "$(port80_public)" ]]; then
        sudo systemctl restart nginx.service
        [[ -z "$(port80_public)" ]] || die 'Port 80 ist weiter von aussen erreichbar (ss -ltn).'
    fi
else
    warn 'nginx, MariaDB und PHP-FPM starten erst, wenn systemd laeuft (WSL neu starten).'
fi

#--- MariaDB --------------------------------------------------------------------
# Ubuntu: root meldet sich per unix_socket an, Testdatenbank und anonyme
# Benutzer gibt es nicht mehr. mariadb-secure-installation ist optional.
marker="${XDG_STATE_HOME}/dotfiles/setup-mariadb-secured"
if [[ ! -e "${marker}" ]] && have_systemd && confirm 'mariadb-secure-installation jetzt ausfuehren?' n; then
    sudo mariadb-secure-installation
    mkdir -p "$(dirname "${marker}")"
    touch "${marker}"
fi
unset -f port80_public
unset marker php_version php_socket php_changed nginx_changed
