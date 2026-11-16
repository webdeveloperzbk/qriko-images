#!/bin/sh

set -e

# Дефолтные значения
: ${USER_ID:=82}
: ${GROUP_ID:=82}
: ${USER_NAME:=www-data}
: ${GROUP_NAME:=www-data}
: ${START_ROADRUNNER:=true}
: ${START_REVERB:=false}
: ${START_QUEUE:=false}
: ${START_CRON:=false}
: ${START_KAFKA:=false}
: ${REVERB_SERVER_HOST:=0.0.0.0}
: ${REVERB_SERVER_PORT:=8080}
export REVERB_SERVER_HOST REVERB_SERVER_PORT

queue_services="laravel_queue_payments laravel_queue_interactive laravel_queue_files laravel_queue_default laravel_queue_mailing laravel_queue_wss"

# Запускаем только очереди, выбранные для этого приложения.
: "${QUEUE_NAMES:=default}"
for queue in $QUEUE_NAMES; do
    case "$queue" in
        payments|interactive|files|default|mailing|wss) ;;
        *) echo "Unsupported queue: $queue" >&2; exit 1 ;;
    esac
done
export QUEUE_NAMES

# Возвращает свободное имя пользователя или группы.
# Числовой ID добавляется к имени, чтобы результат был предсказуемым.
get_available_name() {
    DATABASE="$1"
    REQUESTED_NAME="$2"
    REQUESTED_ID="$3"
    CANDIDATE_NAME="${REQUESTED_NAME}_${REQUESTED_ID}"
    SUFFIX=0

    while getent "$DATABASE" "$CANDIDATE_NAME" >/dev/null 2>&1; do
        SUFFIX=$((SUFFIX + 1))
        CANDIDATE_NAME="${REQUESTED_NAME}_${REQUESTED_ID}_${SUFFIX}"
    done

    printf '%s\n' "$CANDIDATE_NAME"
}

# Создаёт пользователя и группу либо получает существующие по UID/GID.
# UID/GID имеют приоритет над именами: именно числовые ID определяют
# владельца файлов на хосте при использовании bind mount.
create_user_and_group() {
    case "$USER_ID" in
        ''|*[!0-9]*)
            echo "USER_ID must be a non-negative integer: $USER_ID" >&2
            exit 1
            ;;
    esac

    case "$GROUP_ID" in
        ''|*[!0-9]*)
            echo "GROUP_ID must be a non-negative integer: $GROUP_ID" >&2
            exit 1
            ;;
    esac

    REQUESTED_GROUP_NAME="$GROUP_NAME"
    GROUP_BY_ID=$(getent group "$GROUP_ID" | cut -d: -f1 || true)
    GROUP_BY_NAME=$(getent group "$REQUESTED_GROUP_NAME" | cut -d: -f1 || true)

    if [ -n "$GROUP_BY_ID" ]; then
        # Условие 1: GID уже занят.
        # Используем реальное имя этой группы, даже если запрошено другое имя.
        # Так GROUP_NAME и числовой владелец файлов всегда относятся к одной группе.
        GROUP_NAME="$GROUP_BY_ID"
        if [ "$GROUP_NAME" != "$REQUESTED_GROUP_NAME" ]; then
            echo "GID $GROUP_ID belongs to group '$GROUP_NAME'; requested name '$REQUESTED_GROUP_NAME' will not be used"
        else
            echo "Using existing group: $GROUP_NAME (GID: $GROUP_ID)"
        fi
    elif [ -n "$GROUP_BY_NAME" ]; then
        # Условие 2: GID свободен, но имя принадлежит группе с другим GID.
        # Создаём группу с требуемым GID под уникальным именем.
        GROUP_NAME=$(get_available_name group "$REQUESTED_GROUP_NAME" "$GROUP_ID")
        addgroup -g "$GROUP_ID" "$GROUP_NAME"
        echo "Group name '$REQUESTED_GROUP_NAME' is busy; created '$GROUP_NAME' with GID $GROUP_ID"
    else
        # Условие 3: свободны и GID, и имя.
        # Создаём группу с запрошенными значениями без каких-либо переименований.
        addgroup -g "$GROUP_ID" "$REQUESTED_GROUP_NAME"
        GROUP_NAME="$REQUESTED_GROUP_NAME"
        echo "Created group: $GROUP_NAME (GID: $GROUP_ID)"
    fi

    REQUESTED_USER_NAME="$USER_NAME"
    USER_BY_ID=$(getent passwd "$USER_ID" | cut -d: -f1 || true)
    USER_BY_NAME=$(getent passwd "$REQUESTED_USER_NAME" | cut -d: -f1 || true)

    if [ -n "$USER_BY_ID" ]; then
        # Условие 1: UID уже занят.
        # Используем пользователя с этим UID, поскольку именно UID определяет
        # владельца файлов на хосте, а имя внутри контейнера вторично.
        USER_NAME="$USER_BY_ID"
        if [ "$USER_NAME" != "$REQUESTED_USER_NAME" ]; then
            echo "UID $USER_ID belongs to user '$USER_NAME'; requested name '$REQUESTED_USER_NAME' will not be used"
        else
            echo "Using existing user: $USER_NAME (UID: $USER_ID)"
        fi
    elif [ -n "$USER_BY_NAME" ]; then
        # Условие 2: UID свободен, но имя принадлежит пользователю с другим UID.
        # Создаём пользователя с требуемым UID под уникальным именем.
        USER_NAME=$(get_available_name passwd "$REQUESTED_USER_NAME" "$USER_ID")
        adduser -D -u "$USER_ID" -h "/home/$USER_NAME" -G "$GROUP_NAME" "$USER_NAME"
        echo "User name '$REQUESTED_USER_NAME' is busy; created '$USER_NAME' with UID $USER_ID"
    else
        # Условие 3: свободны и UID, и имя.
        # Создаём пользователя с запрошенными значениями.
        USER_NAME="$REQUESTED_USER_NAME"
        adduser -D -u "$USER_ID" -h "/home/$USER_NAME" -G "$GROUP_NAME" "$USER_NAME"
        echo "Created user: $USER_NAME (UID: $USER_ID)"
    fi

    # Существующий пользователь, найденный по UID, может не состоять в выбранной
    # группе. Добавляем его только при отсутствии членства, чтобы addgroup не упал.
    if ! id -Gn "$USER_NAME" | tr ' ' '\n' | grep -Fxq "$GROUP_NAME"; then
        addgroup "$USER_NAME" "$GROUP_NAME"
        echo "Added user '$USER_NAME' to group '$GROUP_NAME'"
    fi

    # Получаем фактические ID после создания/разрешения конфликтов и экспортируем
    # итоговые значения: envsubst использует только переменные окружения.
    USER_ID=$(getent passwd "$USER_NAME" | cut -d: -f3)
    GROUP_ID=$(getent group "$GROUP_NAME" | cut -d: -f3)
    export USER_ID GROUP_ID USER_NAME GROUP_NAME
}

# Only prepare services enabled for this container role.
select_services() {
    managed_services=''
    if [ "$START_QUEUE" = true ]; then
        for queue in $QUEUE_NAMES; do
            managed_services="$managed_services laravel_queue_${queue}"
        done
    fi
    [ "$START_KAFKA" != true ] || managed_services="$managed_services laravel_kafka"
    if [ "$START_REVERB" = true ] && { [ "$START_ROADRUNNER" = true ] || [ "$#" -gt 0 ]; }; then
        managed_services="$managed_services laravel_reverb"
    fi
    [ "$START_CRON" != true ] || managed_services="$managed_services laravel_scheduler"
}

setup_environment() {
    HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
    export HOME
    mkdir -p "$HOME"
    chown "$USER_ID:$GROUP_ID" "$HOME"
    if [ "$USER_NAME" != root ]; then
        addgroup "$USER_NAME" sudo 2>/dev/null || true
    fi
}

process_config_files() {
    envsubst '$PHP_TIMEZONE,$PHP_LATITUDE,$PHP_LONGITUDE,$SRC_CONTAINER' < /usr/local/etc/php/php.ini.template > /usr/local/etc/php/php.ini
    for service in $managed_services; do
        envsubst '$SRC_CONTAINER,$USER_NAME,$GROUP_NAME,$REVERB_SERVER_HOST,$REVERB_SERVER_PORT' < "/etc/init.d/${service}.template" > "/etc/init.d/${service}"
        chmod +x "/etc/init.d/${service}"
    done
}

set_permissions() {
    # Source, vendor and node_modules already belong to the checkout/image owner.
    # Only Laravel's writable directories may need ownership repaired at runtime.
    mkdir -p "$SRC_CONTAINER/storage/logs" "$SRC_CONTAINER/bootstrap/cache" /var/run/php
    chown -R "$USER_ID:$GROUP_ID" "$SRC_CONTAINER/storage" "$SRC_CONTAINER/bootstrap/cache" /var/run/php
    su-exec "$USER_NAME:$GROUP_NAME" test -r "$SRC_CONTAINER/artisan"
    su-exec "$USER_NAME:$GROUP_NAME" test -w "$SRC_CONTAINER/storage/logs"
    su-exec "$USER_NAME:$GROUP_NAME" test -w "$SRC_CONTAINER/bootstrap/cache"
}

prepare_service_logs() {
    for service in $managed_services; do
        for suffix in log err; do
            file="$SRC_CONTAINER/storage/logs/$service.$suffix"
            touch "$file"
            chown "$USER_ID:$GROUP_ID" "$file"
            chmod 0644 "$file"
        done
    done
}

# Docker restart сохраняет файлы OpenRC, но не процессы прошлого запуска.
# Не доверяем одной отметке started: проверяем фактическое состояние службы.
start_managed_service() {
    case "$1" in
        laravel_queue_payments|laravel_queue_interactive|laravel_queue_files|laravel_queue_default|laravel_queue_mailing|laravel_queue_wss|laravel_kafka|laravel_reverb|laravel_scheduler) ;;
        *) echo "Unsupported managed service: $1" >&2; return 1 ;;
    esac

    if rc-service "$1" status >/dev/null 2>&1; then
        return 0
    fi

    # zap сбрасывает состояние OpenRC без отправки сигналов старым PID.
    # Старый PID может уже принадлежать другому процессу нового запуска.
    rc-service "$1" zap
    rm -f "/run/$1.pid"
    rc-service "$1" start
    rc-service "$1" status
}

start_services() {
    if [ -z "$managed_services" ]; then
        return
    fi
    # Docker restart retains OpenRC state; role selection must not use old runlevels.
    for service in $queue_services laravel_kafka laravel_reverb laravel_scheduler; do
        rc-update del "$service" default >/dev/null 2>&1 || true
    done
    openrc default >/dev/null 2>&1 || true

    if [ "$START_CRON" = true ]; then
        envsubst '$SRC_CONTAINER' < /etc/cron.d/cron.template > /tmp/app-crontab
        /usr/bin/crontab -u "$USER_NAME" /tmp/app-crontab
        rm -f /tmp/app-crontab
    fi
    for service in $managed_services; do
        started_services="$started_services $service"
        start_managed_service "$service"
    done
}

# Keep PID 1 alive until the foreground process AND background services stop.
main_pid=''
started_services=''
shutdown() {
    result=$?
    trap - EXIT
    trap '' TERM INT
    set +e
    [ -z "$main_pid" ] || kill -TERM "$main_pid" 2>/dev/null
    # Stop all workers concurrently so each has the full Docker grace period.
    stop_pids=''
    for service in $started_services; do
        rc-service "$service" stop &
        stop_pids="$stop_pids $!"
    done
    for stop_pid in $stop_pids; do
        wait "$stop_pid"
    done
    [ -z "$main_pid" ] || wait "$main_pid"
    exit "$result"
}
trap shutdown EXIT
trap 'exit 0' TERM INT

# Основная инициализация
echo "Starting container initialization..."

select_services "$@"
create_user_and_group
setup_environment
process_config_files
set_permissions
prepare_service_logs
start_services

echo "Container initialization completed"
echo "Running as user: $USER_NAME (ID: $USER_ID)"
echo "Running as group: $GROUP_NAME (ID: $GROUP_ID)"

if [ "$#" -gt 0 ]; then
    su-exec "${USER_NAME}:${GROUP_NAME}" "$@" &
elif [ "$START_ROADRUNNER" = "true" ]; then
    # RoadRunner — основной процесс API-контейнера.
    su-exec "${USER_NAME}:${GROUP_NAME}" /usr/local/bin/php -d variables_order=EGPCS "${SRC_CONTAINER}/artisan" octane:start \
        --rr-config="${SRC_CONTAINER}/${ROADRUNNER_FILE_NAME}" \
        --server=roadrunner \
        --host=0.0.0.0 \
        --rpc-host=127.0.0.1 \
        --rpc-port=6001 \
        --port="${LISTEN_PORT}" \
        --watch \
        --no-interaction \
        --verbose &
elif [ "$START_REVERB" = "true" ]; then
    # В отдельном контейнере Reverb работает на переднем плане.
    su-exec "${USER_NAME}:${GROUP_NAME}" /usr/local/bin/php "${SRC_CONTAINER}/artisan" reverb:start \
        --host="$REVERB_SERVER_HOST" --port="$REVERB_SERVER_PORT" --no-interaction &
else
    echo "Enable START_ROADRUNNER or START_REVERB, or provide a foreground command." >&2
    exit 1
fi
main_pid=$!
wait "$main_pid"
