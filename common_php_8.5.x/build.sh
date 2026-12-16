#!/usr/bin/env bash
# shellcheck source=../build-env.sh
source "$(dirname "${BASH_SOURCE[0]}")/../build-env.sh"

build_php() {
    local mode="$1" base="php-cli-base-$1" version base_image
    version=$(image_tag "$base")
    if [[ "$QRIKO_BUILD_APP_ONLY" == true ]]; then
        base_image="$QRIKO_REGISTRY-$base:$version"
    else
        build_php_base "$base" \
            --build-context php-extensions=../extensions \
            --file base/Dockerfile \
            --build-arg "IMAGE_TAG=$version" base
        # Приложение собирается на проверенной базе именно этого запуска.
        base_image="$QRIKO_REGISTRY-$base@$(<"$QRIKO_DIGESTS/$base.digest")"
    fi

    build_image "app-$mode" \
        --build-context php-services=../services \
        --build-context certs=../../certs \
        --build-arg "BASE_IMAGE=$base_image" \
        --build-arg "VERSION=$version" \
        --build-arg SERVICE_NAME=app \
        --build-arg SRC_CONTAINER=/var/www/app \
        --build-arg LISTEN_PORT=9000 .
}
