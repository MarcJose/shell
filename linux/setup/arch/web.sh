# shellcheck shell=bash
# Web stack: nginx, PHP-FPM, MariaDB, phpMyAdmin (for localhost only)
#------------------------------------------------------------------------------
pacman_install_available nginx mariadb phpmyadmin php php-fpm php-apcu php-cgi php-dblib php-gd \
    php-imagick php-memcached php-odbc php-pgsql php-phpdbg php-redis php-snmp \
    php-sqlite php-tidy php-xsl

#--- PHP ------------------------------------------------------------------------
php_changed=false
install_file php/99-dev.ini /etc/php/conf.d/99-dev.ini
[[ "${FILE_CHANGED}" != true ]] || php_changed=true
# php.ini and other files may turn on some of them already.
php_ini=(/etc/php/php.ini)
for file in /etc/php/conf.d/*.ini; do
    [[ "${file}" == */98-extensions.ini ]] || php_ini+=("${file}")
done
php_missing_extensions "${php_ini[@]}" < "${SETUP_FILES}/php/98-extensions.ini" \
    | write_file /etc/php/conf.d/98-extensions.ini
[[ "${FILE_CHANGED}" != true ]] || php_changed=true
unset php_ini
# These packages have a file of their own, with the extension as a comment.
for file in apcu igbinary imagick memcached redis; do
    file="/etc/php/conf.d/${file}.ini"
    if grep -qE '^;[[:space:]]*extension' "${file}" 2>/dev/null; then
        sudo sed -i -E 's/^;[[:space:]]*(extension)/\1/' "${file}"
        info "turned on: ${file}"
        php_changed=true
    fi
done
unset file

#--- phpMyAdmin -------------------------------------------------------------------
# The secret encrypts the password in the cookie; only root and PHP may read it. sed gets it through
# stdin, as others can see arguments, and sudo writes them to the log.
pma_config=/etc/webapps/phpmyadmin/config.inc.php
sudo chown root:http "${pma_config}"
sudo chmod 0640 "${pma_config}"
if sudo grep -qF "\$cfg['blowfish_secret'] = '';" "${pma_config}"; then
    printf "s/^\\(\$cfg\\['blowfish_secret'\\] = \\)'';/\\\\1'%s';/\n" "$(openssl rand -hex 16)" \
        | sudo sed -i -f - "${pma_config}"
    info "secret: ${pma_config}"
fi
unset pma_config

#--- MariaDB ----------------------------------------------------------------------
# Without this, MariaDB of Arch listens on all addresses.
printf '[mysqld]\nbind-address = 127.0.0.1\n' | write_file /etc/my.cnf.d/90-localhost.cnf
if [[ "${FILE_CHANGED}" == true ]] && have_systemd; then
    sudo systemctl try-restart mariadb.service
fi
if ! sudo test -d /var/lib/mysql/mysql; then
    sudo mariadb-install-db --user=mysql --basedir=/usr --datadir=/var/lib/mysql --skip-test-db >/dev/null
    info 'MariaDB: data directory created'
fi

# The image of Arch for WSL turns off systemd-tmpfiles-setup, which creates the folders of the
# sockets below /run. Without them, both services fail after a restart; so let them do it.
for service in php-fpm:php-fpm mariadb:mysqld; do
    printf '[Service]\nRuntimeDirectory=%s\n' "${service#*:}" \
        | write_file "/etc/systemd/system/${service%:*}.service.d/runtime-directory.conf"
    if [[ "${FILE_CHANGED}" == true ]] && have_systemd; then
        sudo systemctl daemon-reload
    fi
done
unset service

#--- The site -----------------------------------------------------------------------
sudo install -d -m 0755 /etc/nginx/sites-available /etc/nginx/sites-enabled /var/www/html
install_file nginx/fastcgi-php.conf /etc/nginx/snippets/fastcgi-php.conf
[[ -e /etc/nginx/sites-enabled/default ]] || sudo ln -s ../sites-available/default /etc/nginx/sites-enabled/default
web_user=http
php_socket=/run/php-fpm/php-fpm.sock
php_service=php-fpm.service
phpmyadmin_dir=/usr/share/webapps/phpMyAdmin
# shellcheck source=../common/web-site.sh
. "${SETUP_DIR}/common/web-site.sh"
