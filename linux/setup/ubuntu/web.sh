# shellcheck shell=bash
# Web stack: nginx, PHP-FPM, MariaDB, phpMyAdmin (for localhost only)
#------------------------------------------------------------------------------
# PHP extensions. No longer part of the core since PHP 8.4, or without a package:
# imap, pspell, xmlrpc; json is built in.
php_extensions=(apcu bcmath bz2 cgi cli common curl fpm gd gmp imagick intl ldap mbstring
                memcached mysql odbc phpdbg readline redis snmp soap sqlite3 sybase tidy xml zip)

# php-fpm first: phpMyAdmin depends on "libapache2-mod-php | php-fpm" and would bring
# in Apache otherwise.
apt_install_available nginx mariadb-server "${php_extensions[@]/#/php-}"
# Do not configure a web server automatically (nginx is set up below); create the
# database of phpMyAdmin through dbconfig.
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

# Start page: phpinfo() (reachable through localhost only).
sudo rm -f /var/www/html/index.html /var/www/html/index.nginx-debian.html
printf '<?php\nphpinfo();\n' | write_file /var/www/html/index.php 0644 "${SETUP_USER}:www-data"
[[ -e /var/www/html/phpmyadmin ]] || sudo ln -s /usr/share/phpmyadmin /var/www/html/phpmyadmin

# /var/www/html belongs to the user (development), nginx reads through the group.
sudo chown -R "${SETUP_USER}:www-data" /var/www/html
sudo find /var/www/html -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
# phpMyAdmin stays with the package (root). The old setup gave it to the user, so
# PHP-FPM would have run code that the user can change.
if [[ "$(stat -c %U /usr/share/phpmyadmin 2>/dev/null)" != root ]] && [[ -d /usr/share/phpmyadmin ]]; then
    sudo chown -R root:root /usr/share/phpmyadmin
    sudo chmod -R u=rwX,go=rX /usr/share/phpmyadmin
    info 'phpMyAdmin files belong to root again.'
fi

sudo nginx -t -q || die 'Invalid nginx configuration (see above).'

# Prints the listeners on port 80 that are not on loopback only.
port80_public() {
    ss -Hltn 'sport = :80' | awk '$4 !~ /^(127\.|\[::1\])/ { print $4 }'
}

#--- Services -------------------------------------------------------------------
if have_systemd; then
    sudo systemctl enable --now nginx.service mariadb.service "php${php_version}-fpm.service" >/dev/null
    [[ "${php_changed}" == true ]] && sudo systemctl restart "php${php_version}-fpm.service"
    # restart instead of reload: after the installation nginx listens on 0.0.0.0:80 with
    # Ubuntu's site. A reload cannot bind 127.0.0.1:80 beside it, fails silently and
    # leaves the port open to the whole network. Also checked without new files, in
    # case an earlier run stopped before this point.
    if [[ "${nginx_changed}" == true || -n "$(port80_public)" ]]; then
        sudo systemctl restart nginx.service
        [[ -z "$(port80_public)" ]] || die 'Port 80 is still reachable from outside (ss -ltn).'
    fi
else
    warn 'nginx, MariaDB and PHP-FPM start only once systemd runs (restart WSL).'
fi

#--- MariaDB --------------------------------------------------------------------
# Ubuntu: root logs in through unix_socket, and the test database and anonymous users
# are gone. mariadb-secure-installation is optional.
marker="${XDG_STATE_HOME}/dotfiles/setup-mariadb-secured"
if [[ ! -e "${marker}" ]] && have_systemd && confirm 'mariadb-secure-installation jetzt ausfuehren?' n; then
    sudo mariadb-secure-installation
    mkdir -p "$(dirname "${marker}")"
    touch "${marker}"
fi
unset -f port80_public
unset marker php_version php_socket php_changed nginx_changed
