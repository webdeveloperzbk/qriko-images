#!/bin/sh

set -e

# Дефолтные значения
: "${USER_ID:=82}"
: "${GROUP_ID:=82}"
: "${USER_NAME:=www-data}"
: "${GROUP_NAME:=www-data}"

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

setup_environment() {
    HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
    export HOME
    mkdir -p "$HOME"
    chown "$USER_ID:$GROUP_ID" "$HOME"
}

process_config_files() {
    envsubst '$PHP_TIMEZONE,$PHP_LATITUDE,$PHP_LONGITUDE' < /usr/local/etc/php/php.ini.template > /usr/local/etc/php/php.ini
}

set_permissions() {
    # Source, vendor and node_modules already belong to the checkout/image owner.
    # Only Laravel's writable directories may need ownership repaired at runtime.
    mkdir -p "$SRC_CONTAINER/storage/app/private" "$SRC_CONTAINER/storage/app/public" \
        "$SRC_CONTAINER/storage/framework/cache/data" "$SRC_CONTAINER/storage/framework/sessions" \
        "$SRC_CONTAINER/storage/framework/views" "$SRC_CONTAINER/storage/logs" "$SRC_CONTAINER/bootstrap/cache" /var/run/php
    chown "$USER_ID:$GROUP_ID" "$SRC_CONTAINER/storage" "$SRC_CONTAINER/storage/app" \
        "$SRC_CONTAINER/storage/app/private" "$SRC_CONTAINER/storage/app/public"
    chown -R "$USER_ID:$GROUP_ID" "$SRC_CONTAINER/storage/framework" "$SRC_CONTAINER/storage/logs" \
        "$SRC_CONTAINER/bootstrap/cache" /var/run/php
    su-exec "$USER_NAME:$GROUP_NAME" test -r "$SRC_CONTAINER/artisan"
    su-exec "$USER_NAME:$GROUP_NAME" test -w "$SRC_CONTAINER/storage/logs"
    su-exec "$USER_NAME:$GROUP_NAME" test -w "$SRC_CONTAINER/bootstrap/cache"
}

create_user_and_group
setup_environment
process_config_files
set_permissions

exec su-exec "$USER_NAME:$GROUP_NAME" /start.sh "$@"
