#!/bin/bash
set -e

WP_DIR=/var/www/html

# 1. First start: copy WordPress into the shared volume
if [ ! -f "$WP_DIR/index.php" ]; then
    echo "[entrypoint] Copying WordPress files to $WP_DIR ..."
    cp -a /usr/src/wordpress/. "$WP_DIR/"
    chown -R www-data:www-data "$WP_DIR"
fi

# 2. Generate wp-config.php (with random salts) if missing
if [ ! -f "$WP_DIR/wp-config.php" ]; then
    echo "[entrypoint] Generating wp-config.php ..."
    cp /usr/src/wp-config.php.template "$WP_DIR/wp-config.php"
    for key in AUTH_KEY SECURE_AUTH_KEY LOGGED_IN_KEY NONCE_KEY \
               AUTH_SALT SECURE_AUTH_SALT LOGGED_IN_SALT NONCE_SALT; do
        sed -i "s/put_${key}_here/$(openssl rand -hex 32)/" "$WP_DIR/wp-config.php"
    done
    chown www-data:www-data "$WP_DIR/wp-config.php"
fi

# 3. Wait for the database (max ~60s)
DB_HOST="${WORDPRESS_DB_HOST:-db:3306}"
if [[ "$DB_HOST" == *:* ]]; then host="${DB_HOST%%:*}"; port="${DB_HOST##*:}"; else host="$DB_HOST"; port=3306; fi
echo "[entrypoint] Waiting for database at $host:$port ..."
for i in $(seq 1 30); do
    if (echo > /dev/tcp/"$host"/"$port") 2>/dev/null; then
        echo "[entrypoint] Database is reachable."
        break
    fi
    sleep 2
done

exec "$@"
