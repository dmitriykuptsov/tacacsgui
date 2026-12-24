#!/bin/bash
set -e
cd "$(dirname "$0")"

# Docker runs this branch on every container start. The image contains the
# packages and application. The mounted volumes hold the persistent state.
if [[ ${1:-} == --container ]]; then
    set -uo pipefail
    cd /opt/tacacsgui
    state=/var/lib/tacacsgui
    socket=/run/mysqld/mysqld.sock
    sql=(mysql --protocol=socket --socket="$socket" --batch --skip-column-names)

    install -d -o mysql -g mysql -m 0755 /run/mysqld
    install -d -o mysql -g mysql -m 0750 /var/lib/mysql
    # Recreate missing log directories on both new and existing Docker volumes.
    install -d -o root -g www-data -m 2750 "$state" /var/log/tac_plus \
        /var/log/tac_plus/{access,accounting,authentication}
    # Upstream opens tacacs.log relative to the Gunicorn working directory.
    touch /var/log/tac_plus/tacacs.log
    chown www-data:www-data /var/log/tac_plus/tacacs.log
    chmod 0640 /var/log/tac_plus/tacacs.log
    ln -sfn /var/log/tac_plus/tacacs.log tacacs.log
    # A recreated container can have a live configuration before a new file is staged.
    echo '* * * * * root test -s /var/tmp/tac_plus.cfg && /opt/tacacsgui/deployment/synchronizer.sh' > /etc/cron.d/tacacsgui

    if [[ ! -d /var/lib/mysql/mysql ]]; then
        mysqld --initialize-insecure --user=mysql --datadir=/var/lib/mysql
    fi

    shutdown() {
        trap - EXIT INT TERM
        if [[ -n ${web_pid:-} ]]; then kill -TERM "$web_pid" 2>/dev/null || true; fi
        if [[ -n ${cron_pid:-} ]]; then kill -TERM "$cron_pid" 2>/dev/null || true; fi
        if [[ -f /run/tac_plus.pid ]]; then /etc/init.d/tac_plus stop || true; fi
        kill -TERM "$db_pid" 2>/dev/null || true
        wait || true
    }
    mysqld --user=mysql --datadir=/var/lib/mysql --socket="$socket" --pid-file=/run/mysqld/mysqld.pid \
        --skip-networking --mysqlx=0 --plugin-load-add=auth_socket.so --secure-file-priv=NULL &
    db_pid=$!
    trap shutdown EXIT
    trap 'exit 0' TERM INT
    for attempt in {1..90}; do
        if "${sql[@]}" -e 'SELECT 1' >/dev/null 2>&1; then break; fi
        kill -0 "$db_pid"
        sleep 1
    done

    "${sql[@]}" <<'SQL'
    ALTER USER 'root'@'localhost' IDENTIFIED WITH auth_socket;
    CREATE USER IF NOT EXISTS 'www-data'@'localhost' IDENTIFIED WITH auth_socket;
    GRANT SELECT, INSERT, UPDATE, DELETE ON tacacsgui.* TO 'www-data'@'localhost';
SQL

    # Keep the initial password with its database. Never re-import an existing schema.
    database=$("${sql[@]}" -e "SHOW DATABASES LIKE 'tacacsgui'")
    if [[ -z "$database" ]]; then
        (umask 077; python3 -c 'import secrets; print(secrets.token_hex(20))' > /var/lib/mysql/.gui-admin-password)
        {
            printf "SET @admin_password = '%s', @admin_salt = HEX(RANDOM_BYTES(16));\n" "$(cat /var/lib/mysql/.gui-admin-password)"
            cat database/schema.sql
        } | "${sql[@]}"
    fi
    if [[ ! -s "$state/session-key" ]]; then
        (umask 077; head -c 32 /dev/urandom > "$state/session-key")
        chgrp www-data "$state/session-key"
        chmod 0640 "$state/session-key"
    fi

    # The upstream scheduler rebuilds /var/tmp/tac_plus.cfg once per minute.
    if [[ -s /usr/local/etc/tac_plus.cfg ]]; then
        /etc/init.d/tac_plus start
    fi
    cron -f &
    cron_pid=$!
    gunicorn --umask 0077 --user www-data --group www-data --workers 1 --threads 4 --bind 0.0.0.0:8080 app:app &
    web_pid=$!

    # Compose restarts the whole unit if any required process exits.
    wait -n "$db_pid" "$cron_pid" "$web_pid" || true
    echo 'A required service exited.' >&2
    exit 1
fi

if (( $# )); then
    echo "Usage: $0 [--container]" >&2
    exit 1
fi

# Interactive installation on a Linux host.
sudo apt-get update
sudo apt-get install python3
sudo apt-get install python3-pip
sudo apt-get install mysql-server
sudo apt-get install mysql-client

echo "Would you like to configure MySQL? (Y/N)"
read answer
if [[ "$answer" == "Y" || "$answer" == "y" ]]
then
	echo "ALTER USER 'root'@'localhost' IDENTIFIED WITH mysql_native_password BY 'NigAfDov';" > reset.sql
	sudo mysql -uroot < reset.sql
	rm reset.sql
fi

sudo apt-get install python3-mysqldb

sudo pip3 install flask
sudo pip3 install flask_wtf
sudo pip3 install flask-sqlalchemy
sudo pip3 install apscheduler

echo "Creating TACACSGUI folder"
sudo mkdir -p /opt/tacacsgui
sudo chown www-data:www-data -R /opt/tacacsgui

echo "Would you like to reset the database TACACSGUI? (Y/N)"
read answer
if [[ "$answer" == "Y" || "$answer" == "y" ]]
then
	{ echo 'DROP DATABASE IF EXISTS tacacsgui;'; cat ../database/schema.sql; } | mysql -uroot -pNigAfDov
fi

sudo rsync -rv ../app ../run.py ../config.py ../deployment/synchronizer.sh /opt/tacacsgui/
sudo chown www-data:www-data -R /opt/tacacsgui
sudo rsync -rv ../systemd/tacacsgui.service /etc/systemd/system/
sudo systemctl enable tacacsgui
sudo systemctl start tacacsgui
echo "* * * * *	root	/bin/bash /opt/tacacsgui/synchronizer.sh" >> /etc/crontab
sudo service cron reload
