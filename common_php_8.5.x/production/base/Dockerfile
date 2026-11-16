ARG PHP_VER=8.5.12
ARG COMPOSER_VER=2.11.1

FROM composer:${COMPOSER_VER} AS composer

FROM php:${PHP_VER}-cli-alpine3.24

ARG PIE_VER=1.5.5
ARG REDIS_VER=6.3.0
ARG RDKAFKA_VER=6.0.5
ARG IMAGE_TAG=8.5.12-alpine3.24

ENV USER_ID=2048 \
    GROUP_ID=2048 \
    USER_NAME=menufolio \
    GROUP_NAME=menufolio

# Environment variables
ENV REDIS_VER=${REDIS_VER} \
    RDKAFKA_VER=${RDKAFKA_VER}

LABEL name="ghcr.io/webdeveloperzbk/menufolio-php-cli-base-production:${IMAGE_TAG}"

# System upgrade, install packages and PHP extensions in optimized layers
RUN apk add --no-cache \
        libjpeg-turbo \
        libwebp \
        libxpm \
        freetype \
        libavif \
        libpng \
        imagemagick imagemagick-jpeg imagemagick-webp imagemagick-heic \
        icu-libs \
        gettext-envsubst \
        openrc \
        sudo \
        su-exec \
        busybox-mdev-openrc \
        tzdata \
        libxslt \
        libpq \
        libzip \
        librdkafka && \
    # Build PHP extensions in single optimized layer
    apk add --no-cache --virtual .build-deps-php \
        $PHPIZE_DEPS \
        automake \
        libtool \
        linux-headers \
        libjpeg-turbo-dev \
        libwebp-dev \
        libxpm-dev \
        freetype-dev \
        libavif-dev \
        libpng-dev \
        icu-dev \
        libxslt-dev \
        libpq-dev \
        libzip-dev \
        librdkafka-dev && \
    # Install PHP extensions
    docker-php-ext-configure gd --with-jpeg --with-webp --with-xpm --with-freetype --with-avif && \
    docker-php-ext-install \
        gd \
        pgsql \
        pdo_pgsql \
        intl \
        xsl \
        zip \
        exif \
        pcntl \
        bcmath \
        shmop \
        sockets && \
    # Install PIE and PHP extensions
    curl -fsSL -o /usr/local/bin/pie \
        "https://github.com/php/pie/releases/download/${PIE_VER}/pie.phar" && \
    chmod +x /usr/local/bin/pie && \
    pie install "phpredis/phpredis:${REDIS_VER}" "rdkafka/rdkafka:${RDKAFKA_VER}" && \
    # Remove the build-only installer, sources and caches in this layer
    apk del .build-deps-php && \
    rm -f /usr/local/bin/pie && \
    rm -rf /tmp/* /root/.cache /root/.composer /root/.config/composer /var/cache/apk/*

COPY --from=composer /usr/bin/composer /usr/local/bin/composer

# Setup sudo
RUN addgroup -S sudo && \
  echo "%sudo ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/nopasswd && \
  chmod 440 /etc/sudoers.d/nopasswd

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Europe/Moscow

RUN cp "/usr/share/zoneinfo/${TZ}" /etc/localtime && echo "${TZ}" > /etc/timezone

# Smoke tests
RUN php --version && \
    composer --version && \
    php -r 'foreach (["gd", "pdo_pgsql", "intl", "xsl", "zip", "pcntl", "sockets", "redis", "rdkafka"] as $ext) { if (!extension_loaded($ext)) { fwrite(STDERR, "Missing extension: {$ext}\n"); exit(1); } }'
