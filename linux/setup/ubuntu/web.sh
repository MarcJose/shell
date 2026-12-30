# shellcheck shell=bash
# Web stack: nginx, PHP-FPM, MariaDB, phpMyAdmin (for localhost only)
#------------------------------------------------------------------------------
# PHP extensions. No longer part of the core since PHP 8.4, or without a package:
# imap, pspell, xmlrpc; json is built in.
php_extensions=(apcu bcmath bz2 cgi cli common curl fpm gd gmp imagick intl ldap mbstring
                memcached mysql odbc pgsql phpdbg readline redis snmp soap sqlite3 sybase tidy xml zip)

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

# phpMyAdmin stays with the package (root). The old setup gave it to the user, so
# PHP-FPM would have run code that the user can change.
if [[ "$(stat -c %U /usr/share/phpmyadmin 2>/dev/null)" != root ]] && [[ -d /usr/share/phpmyadmin ]]; then
    sudo chown -R root:root /usr/share/phpmyadmin
    sudo chmod -R u=rwX,go=rX /usr/share/phpmyadmin
    info 'phpMyAdmin files belong to root again.'
fi

web_user=www-data
php_service="php${php_version}-fpm.service"
phpmyadmin_dir=/usr/share/phpmyadmin
unset php_version
# shellcheck source=../common/web-site.sh
. "${SETUP_DIR}/common/web-site.sh"
