FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

# PHP 8.3 FPM + extensions required/recommended by WordPress
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      php8.3-fpm php8.3-mysql php8.3-gd php8.3-mbstring php8.3-xml \
      php8.3-curl php8.3-zip php8.3-intl \
      curl ca-certificates openssl \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /run/php

# Download WordPress into a staging directory (copied to the volume at first start)
RUN curl -fsSL https://wordpress.org/latest.tar.gz -o /tmp/wp.tar.gz \
 && mkdir -p /usr/src/wordpress \
 && tar -xzf /tmp/wp.tar.gz -C /usr/src/wordpress --strip-components=1 \
 && rm /tmp/wp.tar.gz

COPY www.conf /etc/php/8.3/fpm/pool.d/www.conf
COPY php-wordpress.ini /etc/php/8.3/fpm/conf.d/99-wordpress.ini
COPY wp-config.php.template /usr/src/wp-config.php.template
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

WORKDIR /var/www/html
EXPOSE 9000

ENTRYPOINT ["entrypoint.sh"]
CMD ["php-fpm8.3", "-F"]
