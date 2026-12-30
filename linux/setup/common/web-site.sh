# shellcheck shell=bash
# The site for localhost, and the services; the web modules source this
#------------------------------------------------------------------------------
# They set web_user, php_socket, php_service, php_changed and phpmyadmin_dir.
: "${web_user:?}" "${php_socket:?}" "${php_service:?}" "${php_changed:?}" "${phpmyadmin_dir:?}"

#--- nginx ----------------------------------------------------------------------
sudo install -d -o "${web_user}" -g "${web_user}" -m 0755 /var/cache/nginx/proxy_cache /var/cache/nginx/proxy_temp
sed "s/^user .*/user      ${web_user};/" "${SETUP_FILES}/nginx/nginx.conf" | write_file /etc/nginx/nginx.conf
nginx_changed="${FILE_CHANGED}"
sed "s#@PHP_FPM_SOCKET@#${php_socket}#" "${SETUP_FILES}/nginx/default.conf" \
    | write_file /etc/nginx/sites-available/default
[[ "${FILE_CHANGED}" == true ]] && nginx_changed=true

# Start page: phpinfo() (reachable through localhost only).
sudo rm -f /var/www/html/index.html /var/www/html/index.nginx-debian.html
printf '<?php\nphpinfo();\n' | write_file /var/www/html/index.php 0644 "${SETUP_USER}:${web_user}"
[[ -e /var/www/html/phpmyadmin ]] || sudo ln -s "${phpmyadmin_dir}" /var/www/html/phpmyadmin

# /var/www/html belongs to the user (development), nginx reads through the group.
sudo chown -R "${SETUP_USER}:${web_user}" /var/www/html
sudo find /var/www/html -type d -exec chmod 0755 {} + -o -type f -exec chmod 0644 {} +
sudo nginx -t -q || die 'Invalid nginx configuration (see above).'

# Prints the listeners on port 80 that are not on loopback only.
port80_public() {
    ss -Hltn 'sport = :80' | awk '$4 !~ /^(127\.|\[::1\])/ { print $4 }'
}

#--- Services -------------------------------------------------------------------
if have_systemd; then
    # Distributions in WSL share the network, so another one may have the ports already.
    for service in "${php_service}" mariadb.service nginx.service; do
        sudo systemctl enable --now "${service}" >/dev/null \
            || warn "${service} does not start. Is its port in use, such as by another distribution in WSL?"
    done
    unset service
    if [[ "${php_changed}" == true ]]; then sudo systemctl restart "${php_service}"; fi
    # restart instead of reload: after the installation nginx listens on 0.0.0.0:80 with
    # Ubuntu's site. A reload cannot bind 127.0.0.1:80 beside it, fails silently and
    # leaves the port open to the whole network. Also checked without new files, in
    # case an earlier run stopped before this point.
    if [[ "${nginx_changed}" == true || -n "$(port80_public)" ]]; then
        sudo systemctl restart nginx.service || warn 'nginx does not start (systemctl status nginx).'
        [[ -z "$(port80_public)" ]] || die 'Port 80 is still reachable from outside (ss -ltn).'
    fi
else
    warn 'nginx, MariaDB and PHP-FPM start only once systemd runs (restart WSL).'
fi

#--- MariaDB --------------------------------------------------------------------
# root logs in through unix_socket, and the test database and anonymous users
# are gone. mariadb-secure-installation is optional.
marker="${XDG_STATE_HOME}/dotfiles/setup-mariadb-secured"
if [[ ! -e "${marker}" ]] && have_systemd && confirm 'Run mariadb-secure-installation now?' n; then
    sudo mariadb-secure-installation
    mkdir -p "$(dirname "${marker}")"
    touch "${marker}"
fi
unset -f port80_public
unset marker web_user php_socket php_service php_changed phpmyadmin_dir nginx_changed
