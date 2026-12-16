#!/usr/bin/env bash

QRIKO_IMAGES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.env
source "${QRIKO_IMAGES_ROOT}/.env"
QRIKO_REGISTRY=ghcr.io/webdeveloperzbk/qriko

image_tag() {
    case "$1" in
        runtime) echo "php${PHP_VER}-nodejs${NODE_VER}" ;;
        php-cli-base-local|app-local) echo "${PHP_VER}-node${NODE_VER}-alpine3.25" ;;
        php-cli-base-production|app-production) echo "${PHP_VER}-alpine3.25" ;;
        frontend-ssr) echo "$NODE_VER" ;;
        hmr-local) echo "${NODE_VER}-alpine3.25" ;;
        nginx-local|nginx-production) echo "${NGINX_VER}-alpine3.24" ;;
        postgres) echo "${POSTGRES_VER}-postgis${POSTGIS_VER}-alpine3.25" ;;
        *) echo "Unknown image: $1" >&2; return 1 ;;
    esac
}

build_image() {
    local name="$1" repo="$QRIKO_REGISTRY-$1" metadata digest
    shift
    : "${QRIKO_PLATFORMS:?Missing build platforms}" "${QRIKO_DIGESTS:?Missing digest directory}"
    mkdir -p "$QRIKO_DIGESTS"
    metadata="$QRIKO_DIGESTS/$name.json"

    # Версионный тег назначит отдельное задание после проверок всей матрицы.
    docker buildx build --platform "$QRIKO_PLATFORMS" \
        --cache-from "type=registry,ref=$repo:buildcache" \
        --cache-to "type=registry,ref=$repo:buildcache,mode=max,oci-mediatypes=true,image-manifest=true" \
        --label "org.opencontainers.image.source=https://github.com/$GITHUB_REPOSITORY" \
        --label "org.opencontainers.image.revision=$GITHUB_SHA" \
        --metadata-file "$metadata" --provenance=mode=min \
        --output "type=image,name=$repo,push-by-digest=true,name-canonical=true,push=true" "$@"

    digest=$(jq -er '."containerimage.digest" | select(test("^sha256:[0-9a-f]{64}$"))' "$metadata")
    bash "$QRIKO_IMAGES_ROOT/.github/ci/verify-image.sh" "$name" "$repo@$digest"
    printf '%s\n' "$digest" > "$QRIKO_DIGESTS/$name.digest"
}

build_php_base() {
    local name="$1"
    shift
    local args=(
        --build-arg "PHP_VER=$PHP_VER"
        --build-arg "PIE_VER=$PIE_VER"
        --build-arg "PIE_SHA256=$PIE_SHA256"
        --build-arg "REDIS_VER=$REDIS_VER"
    )
    if [[ "$name" != php-cli-base-production ]]; then
        args+=(--build-arg "NODE_VER=$NODE_VER" --build-arg "COMPOSER_VER=$COMPOSER_VER")
    fi
    build_image "$name" "${args[@]}" "$@"
}
