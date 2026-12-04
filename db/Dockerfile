FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

LABEL description="Image MariaDB personnalisee pour WordPress"

RUN apt-get update \
 && apt-get install -y --no-install-recommends mariadb-server \
 && rm -rf /var/lib/apt/lists/* \
 && rm -rf /var/lib/mysql/* \
 && mkdir -p /run/mysqld \
 && chown mysql:mysql /run/mysqld

# Ecoute sur toutes les interfaces du reseau Docker + utf8mb4 (accents, emojis)
COPY mariadb-wordpress.cnf /etc/mysql/mariadb.conf.d/99-wordpress.cnf
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

VOLUME /var/lib/mysql
EXPOSE 3306

ENTRYPOINT ["entrypoint.sh"]
CMD ["mariadbd", "--user=mysql"]
