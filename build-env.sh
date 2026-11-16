#!/usr/bin/env bash

# Public Menufolio build versions and image tags.
MENUFOLIO_IMAGES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=.env
source "${MENUFOLIO_IMAGES_ROOT}/.env"

PHP_CLI_TAG="${PHP_VER}-alpine3.24"
PHP_CLI_LOCAL_TAG="${PHP_VER}-node${NODE_VER}-alpine3.24-xdebug"
RUNTIME_TAG="php${PHP_VER}-nodejs${NODE_VER}"
NGINX_TAG="${NGINX_VER}-alpine3.24"

MENUFOLIO_BUILD_ARGS=(
    --build-arg "PHP_VER=${PHP_VER}"
    --build-arg "NODE_VER=${NODE_VER}"
    --build-arg "COMPOSER_VER=${COMPOSER_VER}"
    --build-arg "PIE_VER=${PIE_VER}"
    --build-arg "REDIS_VER=${REDIS_VER}"
    --build-arg "RDKAFKA_VER=${RDKAFKA_VER}"
    --build-arg "XDEBUG_VER=${XDEBUG_VER}"
    --build-arg "NGINX_VER=${NGINX_VER}"
)
