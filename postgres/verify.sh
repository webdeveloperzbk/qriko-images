#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ../build-env.sh

# Отдельная пустая БД проверяет штатный entrypoint и его обработку POSTGRES_DB.
container=$(docker run --detach --platform "$2" --pull=always --network none \
    --tmpfs /var/lib/postgresql \
    -e POSTGRES_USER=qriko_ci -e POSTGRES_DB=qriko_test -e POSTGRES_PASSWORD=ci_only \
    -e POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 "$1")
cleanup() {
    if (( $? != 0 )); then docker logs "$container" >&2 || true; fi
    docker rm --force --volumes "$container" >/dev/null
}
trap cleanup EXIT

# При инициализации временный сервер принимает подключения только по Unix-сокету.
connection=(-h 127.0.0.1 -U qriko_ci -d qriko_test)
deadline=$((SECONDS + 120))
until docker exec "$container" pg_isready -q "${connection[@]}"; do
    if (( SECONDS >= deadline )) || [[ $(docker inspect -f '{{.State.Running}}' "$container") != true ]]; then
        echo "::error::PostgreSQL did not start on $2"
        exit 1
    fi
    sleep 2
done

psql=(docker exec -i --user postgres -e PGPASSWORD=ci_only "$container"
    psql -X -w -v ON_ERROR_STOP=1 "${connection[@]}")
versions=$("${psql[@]}" -Atc "
    SELECT split_part(current_setting('server_version'), ' ', 1), postgis_lib_version(), extversion
    FROM pg_extension WHERE extname = 'postgis'")
if [[ "$versions" != "$POSTGRES_VER|$POSTGIS_VER|$POSTGIS_VER" ]]; then
    echo "::error::Unexpected PostgreSQL, PostGIS library or extension version on $2: $versions"
    exit 1
fi
"${psql[@]}" < verify.sql
