ARG PHP_VER=8.5.13
ARG NODE_VER=26.15.0
ARG COMPOSER_VER=2.11.4

FROM node:${NODE_VER}-alpine3.25 AS node

FROM composer:${COMPOSER_VER} AS composer

FROM php:${PHP_VER}-cli-alpine3.25

ARG PIE_VER=1.6.4
ARG PIE_SHA256
ARG REDIS_VER=6.3.0
ARG IMAGE_TAG=8.5.13-node26.15.0-alpine3.25

LABEL name="ghcr.io/webdeveloperzbk/qriko-php-cli-base-local:${IMAGE_TAG}"

RUN --mount=type=bind,from=php-extensions,target=/build-php \
    sh -eu /build-php/install.sh

RUN apk add --no-cache gettext-envsubst su-exec tzdata \
        libatomic libstdc++ iputils-ping mc vim nano bash bash-completion git && \
    git config --system --add safe.directory /var/www/app

COPY --from=composer /usr/bin/composer /usr/local/bin/composer
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm

# Create symbolic links - matching official image structure
RUN ln -s /usr/local/bin/node /usr/local/bin/nodejs && \
    ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Europe/Moscow

RUN cp "/usr/share/zoneinfo/${TZ}" /etc/localtime && echo "${TZ}" > /etc/timezone

RUN php --version && composer --version && node --version && npm --version && npx --version
