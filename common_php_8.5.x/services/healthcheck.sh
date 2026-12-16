#!/bin/sh
set -eu

if [ "${START_REVERB:-false}" = true ]; then
    exec php -n -r '
        $socket = @fsockopen("127.0.0.1", (int) (getenv("REVERB_SERVER_PORT") ?: 8080), $errno, $error, 2);
        if ($socket === false) { exit(1); }
        fclose($socket);
    '
fi

# Проверка зависимостей проходит через работающий воркер Laravel.
status=$(curl --noproxy '*' -sS --max-time 3 -o /dev/null -w '%{http_code}' \
    "http://127.0.0.1:${LISTEN_PORT:-9000}/api/ready")
[ "$status" = 204 ]
