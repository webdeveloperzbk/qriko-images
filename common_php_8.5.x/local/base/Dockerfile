ARG PHP_VER=8.5.12
ARG NODE_VER=24.22.0
ARG COMPOSER_VER=2.11.1

FROM node:${NODE_VER}-alpine3.24 AS node

FROM composer:${COMPOSER_VER} AS composer

FROM php:${PHP_VER}-cli-alpine3.24

ARG PIE_VER=1.5.5
ARG REDIS_VER=6.3.0
ARG RDKAFKA_VER=6.0.5
ARG IMAGE_TAG=8.5.12-node24.22.0-alpine3.24-xdebug
ARG XDEBUG_VER=3.5.3

# Environment variables
ENV REDIS_VER=${REDIS_VER} \
    RDKAFKA_VER=${RDKAFKA_VER} \
    XDEBUG_VER=${XDEBUG_VER}

LABEL name="ghcr.io/webdeveloperzbk/menufolio-php-cli-base-local:${IMAGE_TAG}"

# System upgrade, install packages and PHP extensions in optimized layers
RUN apk add --no-cache \
    libstdc++ \
    libjpeg-turbo \
    libwebp \
    libxpm \
    freetype \
    libavif \
    libpng \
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
    librdkafka \
    imagemagick imagemagick-jpeg imagemagick-webp imagemagick-heic && \
    # Development tools (consider removing in production)
    apk add --no-cache \
        iputils-ping \
        mc \
        vim \
        nano \
        bash \
        bash-completion \
        git

# Build PHP extensions in single optimized layer
RUN apk add --no-cache --virtual .build-deps-php \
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
    docker-php-ext-configure gd \
        --with-jpeg \
        --with-webp \
        --with-xpm \
        --with-freetype \
        --with-avif && \
    docker-php-ext-install \
        pgsql \
        pdo_pgsql \
        gd \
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
    pie install "phpredis/phpredis:${REDIS_VER}" "rdkafka/rdkafka:${RDKAFKA_VER}" "xdebug/xdebug:${XDEBUG_VER}" && \
    # Remove the build-only installer, sources and caches in this layer
    apk del .build-deps-php && \
    rm -f /usr/local/bin/pie && \
    rm -rf /tmp/* /root/.cache /root/.composer /root/.config/composer /var/cache/apk/*

COPY --from=composer /usr/bin/composer /usr/local/bin/composer

# Setup sudo
RUN addgroup -S sudo && \
  echo "%sudo ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/nopasswd && \
  chmod 440 /etc/sudoers.d/nopasswd && \
  # Git configuration
  git config --global --add safe.directory '*'

# Copy Node.js binaries and libraries from official image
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

# Smoke tests
RUN php --version && \
    php -m | grep -q '^redis$' && \
    php -m | grep -q '^rdkafka$' && \
    php -m | grep -q '^xdebug$' && \
    php -m | grep -q '^pdo_pgsql$' && \
    php -m | grep -q '^gd$' && \
    composer --version && \
    node --version && \
    npm --version && \
    npx --version
