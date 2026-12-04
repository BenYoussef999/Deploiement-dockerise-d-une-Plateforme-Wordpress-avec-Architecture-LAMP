#!/bin/bash
set -e

DATADIR=/var/lib/mysql
SOCKET=/run/mysqld/mysqld.sock

: "${MARIADB_ROOT_PASSWORD:?MARIADB_ROOT_PASSWORD is required}"
: "${WORDPRESS_DB_NAME:?WORDPRESS_DB_NAME is required}"
: "${WORDPRESS_DB_USER:?WORDPRESS_DB_USER is required}"
: "${WORDPRESS_DB_PASSWORD:?WORDPRESS_DB_PASSWORD is required}"

# Escape backslashes and single quotes for use inside SQL strings
esc() { local s=${1//\\/\\\\}; echo "${s//\'/\\\'}"; }

mkdir -p /run/mysqld
chown mysql:mysql /run/mysqld "$DATADIR"

# First start only (empty volume): initialise the data directory
if [ ! -d "$DATADIR/mysql" ]; then
    echo "[db] Empty data directory: initialising MariaDB ..."
    mariadb-install-db --user=mysql --datadir="$DATADIR" --skip-test-db > /dev/null

    mariadbd --user=mysql --skip-networking --socket="$SOCKET" &
    pid=$!

    for i in $(seq 1 30); do
        mariadb-admin --socket="$SOCKET" ping --silent 2>/dev/null && break
        sleep 1
    done

    ROOT_PW=$(esc "$MARIADB_ROOT_PASSWORD")
    WP_PW=$(esc "$WORDPRESS_DB_PASSWORD")

    mariadb --socket="$SOCKET" -uroot <<EOSQL
DELETE FROM mysql.global_priv WHERE User='';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${ROOT_PW}';
CREATE DATABASE IF NOT EXISTS \`${WORDPRESS_DB_NAME}\`
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${WORDPRESS_DB_USER}'@'%' IDENTIFIED BY '${WP_PW}';
GRANT ALL PRIVILEGES ON \`${WORDPRESS_DB_NAME}\`.* TO '${WORDPRESS_DB_USER}'@'%';
FLUSH PRIVILEGES;
EOSQL

    mariadb-admin --socket="$SOCKET" -uroot -p"$MARIADB_ROOT_PASSWORD" shutdown
    wait "$pid" || true
    echo "[db] Initialisation done."
fi

exec "$@"
