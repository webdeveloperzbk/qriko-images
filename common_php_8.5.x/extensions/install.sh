#!/bin/sh
set -eu

# Во всех трёх образах используем одинаковые библиотеки и форматы фотографий.
apk add --no-cache \
    libjpeg-turbo libwebp libxpm freetype libavif libpng \
    icu-libs libxslt libpq libzip zlib curl

# PHPIZE_DEPS в официальном образе содержит список пакетов, который нужно разделить.
# shellcheck disable=SC2086
apk add --no-cache --virtual .build-deps-php \
    $PHPIZE_DEPS automake libtool linux-headers \
    libjpeg-turbo-dev libwebp-dev libxpm-dev freetype-dev libavif-dev libpng-dev \
    icu-dev libxslt-dev libpq-dev libzip-dev zlib-dev

docker-php-ext-configure gd --with-jpeg --with-webp --with-xpm --with-freetype --with-avif
set -- pgsql pdo_pgsql gd intl xsl zip exif pcntl bcmath sockets
docker-php-ext-install -j"$(nproc)" "$@"

# Не запускаем загруженный установщик, пока не проверили контрольную сумму выпуска.
curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
    -o /tmp/pie.phar "https://github.com/php/pie/releases/download/${PIE_VER}/pie.phar"
printf '%s  %s\n' "$PIE_SHA256" /tmp/pie.phar | sha256sum -c -
php /tmp/pie.phar install "phpredis/phpredis:${REDIS_VER}"
apk del .build-deps-php
rm -rf /tmp/* /root/.cache /root/.composer /root/.config/composer /var/cache/apk/*

# Проверяем загружаемость модулей после удаления инструментов сборки.
php -r '
    foreach (array_slice($argv, 1) as $extension) {
        if (!extension_loaded($extension)) {
            fwrite(STDERR, "Missing extension: {$extension}\n");
            exit(1);
        }
    }
    foreach (["JPEG", "WebP", "AVIF", "PNG", "XPM", "FreeType"] as $format) {
        if (empty(gd_info()[$format." Support"])) {
            fwrite(STDERR, "Missing GD format: {$format}\n");
            exit(1);
        }
    }
' -- "$@" redis
