#!/bin/sh
set -eu

# Отдельные контейнеры очередей и расписания получают команду из Compose.
if [ "$#" -gt 0 ]; then
    exec "$@"
fi

if [ "${START_REVERB:-false}" = true ]; then
    exec php artisan reverb:start --host="${REVERB_SERVER_HOST:-0.0.0.0}" \
        --port="${REVERB_SERVER_PORT:-8080}" --no-interaction
fi

if [ "${START_ROADRUNNER:-true}" != true ]; then
    echo "No foreground command configured." >&2
    exit 1
fi

# PHP-воркеры локально перезагружаются после правок кода.
if [ "${OCTANE_WATCH:-false}" = true ]; then
    set -- --watch
fi
# При SIGTERM Octane сразу выходит и обрывает даже начатые запросы. Сначала
# останавливаем его дочерний процесс RR и ждём, пока Octane сам завершится.
stop_octane() {
    trap '' INT TERM
    pkill -TERM -P "$octane" '(^|/)rr$' || kill -TERM "$octane" 2>/dev/null || true
    wait "$octane"
    exit $?
}

php -d variables_order=EGPCS artisan octane:start \
    --rr-config="${SRC_CONTAINER}/${ROADRUNNER_FILE_NAME}" \
    --server=roadrunner --host=0.0.0.0 --port="${LISTEN_PORT}" \
    --rpc-host=127.0.0.1 --rpc-port=6001 --no-interaction --verbose "$@" &
octane=$!
trap stop_octane INT TERM
wait "$octane"
