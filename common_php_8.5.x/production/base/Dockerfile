ARG PHP_VER=8.5.13

FROM php:${PHP_VER}-cli-alpine3.25

ARG PIE_VER=1.6.4
ARG PIE_SHA256
ARG REDIS_VER=6.3.0
ARG IMAGE_TAG=8.5.13-alpine3.25

LABEL name="ghcr.io/webdeveloperzbk/qriko-php-cli-base-production:${IMAGE_TAG}"

RUN --mount=type=bind,from=php-extensions,target=/build-php \
    sh -eu /build-php/install.sh

RUN apk add --no-cache tzdata && \
    addgroup -S -g 2048 qriko && \
    adduser -S -D -u 2048 -G qriko -h /home/qriko qriko

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Europe/Moscow

RUN cp "/usr/share/zoneinfo/${TZ}" /etc/localtime && echo "${TZ}" > /etc/timezone

RUN php --version
