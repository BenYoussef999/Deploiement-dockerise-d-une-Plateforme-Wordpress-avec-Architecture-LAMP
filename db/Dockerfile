FROM mariadb:11

LABEL description="Image MariaDB personnalisée pour WordPress"

# Copie du script d'init + correction des fins de ligne Windows (CRLF -> LF)
COPY init.sh /docker-entrypoint-initdb.d/init.sh
RUN sed -i 's/\r$//' /docker-entrypoint-initdb.d/init.sh \
    && chmod +x /docker-entrypoint-initdb.d/init.sh

# Réglages pour WordPress (accents, emojis)
CMD ["--character-set-server=utf8mb4", "--collation-server=utf8mb4_unicode_ci"]

EXPOSE 3306