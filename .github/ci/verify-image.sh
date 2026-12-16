#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ../../build-env.sh

name=$1
reference=$2

# Аттестации BuildKit не являются платформами для запуска контейнера.
manifest=$(docker buildx imagetools inspect --raw "$reference")
if jq -e 'has("manifests")' <<< "$manifest" >/dev/null; then
    descriptors=$(jq -c '[.manifests[] |
        select(.annotations["vnd.docker.reference.type"] != "attestation-manifest") |
        .platform + {digest}]' <<< "$manifest")
else
    descriptors=$(docker buildx imagetools inspect --format '{{json .Image}}' "$reference" |
        jq -c --arg digest "${reference##*@}" '[{os, architecture, variant, digest: $digest}]')
fi

platforms=$(jq -c 'map({
    name: (.os + "/" + .architecture +
        (if .variant then "/" + .variant elif .architecture == "arm64" then "/v8" else "" end)),
    digest
})' <<< "$descriptors")
if ! jq -e --arg expected "$QRIKO_PLATFORMS" '
    (map(.name) | sort) == ($expected | split(",") | sort)
    and all(.[]; .digest | test("^sha256:[0-9a-f]{64}$"))
    and (map(.digest) | unique | length) == length' <<< "$platforms" >/dev/null; then
    echo "::error::Expected $QRIKO_PLATFORMS for $name, got $platforms"
    exit 1
fi

fixture=$(mktemp -d)
trap 'rm -r "$fixture"' EXIT
options=(--rm --network none --pull=always -e HOME=/tmp -e npm_config_cache=/tmp/npm)
case "$name" in
    app-local|hmr-local)
        options+=(-e USER_ID=12345 -e GROUP_ID=12346 -e USER_NAME=qriko -e GROUP_NAME=qriko)
        if [[ "$name" == app-local ]]; then
            # Для проверки entrypoint достаточно читаемого artisan без исходников сервиса.
            touch "$fixture/artisan"
            chmod 644 "$fixture/artisan"
            options+=(-v "$fixture/artisan:/var/www/app/artisan:ro" -e PHP_TIMEZONE=Europe/Moscow
                      -e PHP_LATITUDE=55.7522 -e PHP_LONGITUDE=37.6156)
        fi ;;
    runtime) options+=(--user 12345:12346) ;;
    nginx-*)
        openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
            -out "$fixture/ssl.crt" -keyout "$fixture/ssl.key" 2>/dev/null
        options+=(-v "$fixture:/etc/nginx/ssl:ro") ;;
esac

IFS=, read -ra targets <<< "$QRIKO_PLATFORMS"
for platform in "${targets[@]}"; do
    # Классическое хранилище Docker не может привязать два разных образа к одному digest индекса.
    digest=$(jq -er --arg platform "$platform" '.[] | select(.name == $platform) | .digest' <<< "$platforms")
    image="${reference%@*}@$digest"
    echo "Checking $image on $platform"
    run=(docker run --platform "$platform" "${options[@]}")
    case "$name" in
        postgres)
            bash "$QRIKO_IMAGES_ROOT/postgres/verify.sh" "$image" "$platform" ;;
        nginx-*)
            "${run[@]}" "$image" nginx -v -t 2>&1 | tee "$fixture/nginx.log"
            grep -Fx "nginx version: nginx/$NGINX_VER" "$fixture/nginx.log" ;;
        frontend-ssr)
            "${run[@]}" "$image" -e '
                const assert = require("node:assert/strict");
                const npm = require("node:child_process").execFileSync("npm", ["--version"]);
                assert.equal(process.versions.node, process.argv[1]);
                assert.equal(npm.toString().trim(), process.argv[2]);
                assert.equal(process.getuid(), 2048);
                assert.equal(process.getgid(), 2048);
                assert.equal(process.env.NODE_ENV, "production");
            ' "$NODE_VER" "$NPM_VER" ;;
        *)
            "${run[@]}" -i -e "IMAGE_NAME=$name" -e "PHP_VER=$PHP_VER" -e "REDIS_VER=$REDIS_VER" \
                -e "NODE_VER=$NODE_VER" -e "NPM_VER=$NPM_VER" -e "COMPOSER_VER=$COMPOSER_VER" \
                "$image" sh -eu -s < smoke-test.sh ;;
    esac
done
