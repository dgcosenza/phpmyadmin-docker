#!/usr/bin/env bash
set -euo pipefail

if [[ "${1:-}" == apache2* ]] || [ "${1:-}" = "php-fpm" ]; then

    if [ ! -f /etc/phpmyadmin/config.secret.inc.php ]; then
        secret="$(php -r 'echo substr(base64_encode(random_bytes(24)), 0, 32);')"
        umask 027
        cat > /etc/phpmyadmin/config.secret.inc.php <<EOT
<?php
\$cfg['blowfish_secret'] = '${secret}';
EOT
        chmod 0640 /etc/phpmyadmin/config.secret.inc.php
    fi
    chgrp www-data /etc/phpmyadmin/config.secret.inc.php

    if [ ! -f /etc/phpmyadmin/config.user.inc.php ]; then
        touch /etc/phpmyadmin/config.user.inc.php
    fi
fi

if [ -n "${HIDE_PHP_VERSION:-}" ]; then
    echo "PHP version is now hidden."
    printf 'expose_php = Off\n' > "${PHP_INI_DIR}/conf.d/phpmyadmin-hide-php-version.ini"
fi

if [ -n "${PMA_CONFIG_BASE64:-}" ]; then
    echo "Adding the custom config.inc.php from base64."
    printf '%s' "${PMA_CONFIG_BASE64}" | base64 -d > /etc/phpmyadmin/config.inc.php
fi

if [ -n "${PMA_USER_CONFIG_BASE64:-}" ]; then
    echo "Adding the custom config.user.inc.php from base64."
    printf '%s' "${PMA_USER_CONFIG_BASE64}" | base64 -d > /etc/phpmyadmin/config.user.inc.php
fi

# start: Apache specific settings
if [ -n "${APACHE_PORT:-}" ]; then
    if ! [[ "${APACHE_PORT}" =~ ^[0-9]+$ ]]; then
        echo "ERROR: APACHE_PORT must be numeric." >&2
        exit 1
    fi
    echo "Setting apache port to ${APACHE_PORT}."
    sed -i "/VirtualHost \*:80/c\\<VirtualHost \*:${APACHE_PORT}\>" /etc/apache2/sites-enabled/000-default.conf
    sed -i "/Listen 80/c\\Listen ${APACHE_PORT}" /etc/apache2/ports.conf
    apachectl configtest
fi
# end: Apache specific settings

get_docker_secret() {
    local env_var="${1}"
    local env_var_file="${env_var}_FILE"

    # Check if the variable with name $env_var_file (which is $PMA_PASSWORD_FILE for example)
    # is not empty and export $PMA_PASSWORD as the password in the Docker secrets file

    if [[ -n "${!env_var_file:-}" ]]; then
        export "${env_var}"="$(cat "${!env_var_file}")"
    fi
}

get_docker_secret PMA_USER
get_docker_secret PMA_PASSWORD
get_docker_secret MYSQL_ROOT_PASSWORD
get_docker_secret MYSQL_PASSWORD
get_docker_secret PMA_HOSTS
get_docker_secret PMA_HOST
get_docker_secret PMA_CONTROLHOST
get_docker_secret PMA_CONTROLUSER
get_docker_secret PMA_CONTROLPASS

exec "$@"
