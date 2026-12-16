#!/bin/sh
# Выполняется внутри проверяемого образа через его штатный ENTRYPOINT.
set -eu

check() {
    if [ "$1" != "$2" ]; then
        echo "Expected $1, got $2" >&2
        exit 1
    fi
}

case "$IMAGE_NAME" in
    runtime|app-local|hmr-local) check 12345:12346 "$(id -u):$(id -g)" ;;
    app-production) check 2048:2048 "$(id -u):$(id -g)" ;;
    php-cli-base-production) check 2048:2048 "$(id -u qriko):$(id -g qriko)" ;;
    php-cli-base-local) check 0:0 "$(id -u):$(id -g)" ;;
    *) exit 1 ;;
esac

case "$IMAGE_NAME" in
    runtime|*-local)
        check "v$NODE_VER" "$(node --version)"
        check "$NPM_VER" "$(npm --version)"
        if [ "$IMAGE_NAME" = hmr-local ]; then
            check development "$NODE_ENV"
            test -w "$HOME"
            exit 0
        fi
        export COMPOSER_HOME=/tmp/composer COMPOSER_ALLOW_SUPERUSER=1
        check "$COMPOSER_VER" "$(composer --no-ansi --version | awk '/^Composer version / {print $3}')" ;;
esac

check "$PHP_VER" "$(php -r 'echo PHP_VERSION;')"
check "$REDIS_VER" "$(php -r 'echo phpversion("redis");')"
php <<'PHP'
<?php
foreach (["pgsql", "pdo_pgsql", "gd", "intl", "xsl", "zip", "exif", "pcntl", "bcmath", "sockets"] as $ext) {
    if (!extension_loaded($ext)) {
        fwrite(STDERR, "Missing PHP extension: $ext\n");
        exit(1);
    }
}
foreach (["xdebug", "rdkafka", "shmop", "imagick"] as $ext) {
    if (extension_loaded($ext)) {
        fwrite(STDERR, "Unexpected PHP extension: $ext\n");
        exit(1);
    }
}
PHP

packages=$(apk --no-network --repositories-file /dev/null info)
if echo "$packages" | grep -E '^(librdkafka|imagemagick|openrc)(-|$)' ||
    command -v magick || command -v convert; then
    echo "Unexpected package in $IMAGE_NAME" >&2
    exit 1
fi

case "$IMAGE_NAME" in
    runtime|app-*)
        test -s /usr/local/share/ca-certificates/Russian_Trusted_Root_CA.crt ;;
esac
case "$IMAGE_NAME" in
    app-*)
        check /var/www/app "$PWD"
        test -x /healthcheck.sh
        test -w "$(dirname "$OCTANE_STATE_FILE")"
        check 512M "$(php -r 'echo ini_get("memory_limit");')"
        # CLI выставляет 0 независимо от директивы в загруженном php.ini.
        check 300 "$(php -r 'echo parse_ini_file(php_ini_loaded_file(), false, INI_SCANNER_RAW)["max_execution_time"];')" ;;
esac
if [ "$IMAGE_NAME" = app-local ]; then
    test -w storage/logs
    test -w bootstrap/cache
    check Europe/Moscow "$(php -r 'echo ini_get("date.timezone");')"
fi
