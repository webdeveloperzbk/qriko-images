#!/usr/bin/env bash

set -Eeuo pipefail

cd "$(dirname "$0")"

source ../../build-env.sh

VERSION="${PHP_CLI_LOCAL_TAG}"
DOCKERFILE="Dockerfile"

SERVICES=(
    "app"
)

PORTS=(
    "9000"
)

PATHS=(
    "/var/www/app"
)

if [[ "${MENUFOLIO_BUILD_APP_ONLY:-false}" != true ]]; then
    echo "Building menufolio-php-cli-base..."

    docker buildx build \
        --platform linux/amd64,linux/arm64/v8 \
        --file base/Dockerfile \
        "${MENUFOLIO_BUILD_ARGS[@]}" \
        --build-arg IMAGE_TAG="${VERSION}" \
        --tag "ghcr.io/webdeveloperzbk/menufolio-php-cli-base-local:${VERSION}" \
        --push \
        base
fi

for i in "${!SERVICES[@]}"; do
    SERVICE="${SERVICES[$i]}"
    PORT="${PORTS[$i]}"
    SRC_PATH="${PATHS[$i]}"

    echo "Building ${SERVICE}-local..."

    docker buildx build \
        --platform linux/amd64,linux/arm64/v8 \
        --file "${DOCKERFILE}" \
        --build-context certs=../../certs \
        "${MENUFOLIO_BUILD_ARGS[@]}" \
        --build-arg SERVICE_NAME="${SERVICE}" \
        --build-arg VERSION="${VERSION}" \
        --build-arg SRC_CONTAINER="${SRC_PATH}" \
        --build-arg LISTEN_PORT="${PORT}" \
        --tag "ghcr.io/webdeveloperzbk/menufolio-${SERVICE}-local:${VERSION}" \
        --push \
        .
done
