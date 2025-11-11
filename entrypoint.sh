#!/bin/ash

# set itflow port
sed -i "s/^Listen.*/Listen $ITFLOW_PORT/g" /etc/apache2/httpd.conf

# copy itflow to htdocs, but don't overwrite user dirs
rsync -vhra --delete-after --filter=':- .gitignore' /itflow/ /var/www/localhost/htdocs/ > /dev/null 2>&1

# This updates the config.php file once initialization through setup.php has completed
if [[ -f /var/www/localhost/htdocs/config.php ]]; then
    # Company Name
    sed -i "s/\$config_app_name.*';/\$config_app_name = '$ITFLOW_NAME';/g" /var/www/localhost/htdocs/config.php

    # MariaDB Host
    sed -i "s/\$dbhost.*';/\$dbhost = '$ITFLOW_DB_HOST';/g" /var/www/localhost/htdocs/config.php

    # Database Password
    sed -i "s/\$dbpassword.*';/\$dbpassword = '$ITFLOW_DB_PASS';/g" /var/www/localhost/htdocs/config.php

    # Base URL
    sed -i "s/\$config_base_url.*';/\$config_base_url = '$ITFLOW_URL';/g" /var/www/localhost/htdocs/config.php

    # Repo Branch
    sed -i "s/\$repo_branch.*';/\$repo_branch = '$ITFLOW_REPO_BRANCH';/g" /var/www/localhost/htdocs/config.php

    find /var/www/localhost/htdocs -type d -exec chmod 775 {} \;
    find /var/www/localhost/htdocs -type f -exec chmod 664 {} \;
    chmod 640 /var/www/localhost/htdocs/config.php
else
    # Config.php - modified from https://raw.githubusercontent.com/itflow-org/itflow-install-script/main/itflow_install.sh
    INSTALL_ID=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)
    cat <<EOF > /var/www/localhost/htdocs/config.php
<?php
\$dbhost = '${ITFLOW_DB_HOST}';
\$dbusername = 'itflow';
\$dbpassword = '${ITFLOW_DB_PASS}';
\$database = 'itflow';
\$mysqli = mysqli_connect(\$dbhost, \$dbusername, \$dbpassword, \$database) or die('Database Connection Failed');
\$config_app_name = '${ITFLOW_NAME}';
\$config_base_url = '${ITFLOW_URL}';
\$config_https_only = ${ITFLOW_HTTPS};
\$repo_branch = 'master';
\$installation_id = '${INSTALL_ID}';
EOF
    chown apache:apache /var/www/localhost/htdocs/config.php
    chmod 640 /var/www/localhost/htdocs/config.php

    # run db migrations
    # wait for db to be available
    until mariadb --skip-ssl -u itflow -h $ITFLOW_DB_HOST -p"${ITFLOW_DB_PASS}" -e "SELECT 1" &> /dev/null; do
        echo "Waiting for database connection..."
        sleep 5
    done
    mariadb --skip-ssl -u itflow -h $ITFLOW_DB_HOST -p"${ITFLOW_DB_PASS}" itflow < /var/www/localhost/htdocs/db.sql
fi

# Start Cron

crond &

# Execute the command in the dockerfile's CMD
exec "$@"
