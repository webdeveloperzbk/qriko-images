ARG PHP_VER=8.5.12
ARG NODE_VER=24.22.0
ARG COMPOSER_VER=2.11.1

# Stage 1: Node.js official image as source
FROM node:${NODE_VER}-alpine3.24 AS node

# Stage 2: Composer
FROM composer:${COMPOSER_VER} AS composer

# Stage 3: Final PHP image with Node.js
FROM php:${PHP_VER}-cli-alpine3.24

ARG PIE_VER=1.5.5

# Build arguments
ARG REDIS_VER=6.3.0
ARG RDKAFKA_VER=6.0.5

# System upgrade and install packages
RUN apk add --no-cache \
        # Runtime dependencies
        libjpeg-turbo \
        libwebp \
        libxpm \
        freetype \
        libavif \
        libpng \
        icu-libs \
        libxslt \
        libpq \
        libzip \
        zlib \
        libstdc++ \
        librdkafka \
        # Tools
        imagemagick imagemagick-jpeg imagemagick-webp imagemagick-heic \
        unzip \
        git && \
    git config --system --add safe.directory "*" && \
    # Install temporary build dependencies for PHP extensions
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
        zlib-dev  \
        librdkafka-dev && \
    # Configure and install PHP extensions
    docker-php-ext-configure gd --with-jpeg --with-webp --with-xpm --with-freetype --with-avif && \
    docker-php-ext-install -j"$(nproc)" \
        intl \
        pgsql \
        pdo_pgsql \
        gd \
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

# Install Composer
COPY --from=composer /usr/bin/composer /usr/local/bin/composer

# Copy Node.js binaries and libraries from official image
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm

# Create symbolic links - matching official image structure
RUN ln -s /usr/local/bin/node /usr/local/bin/nodejs && \
    ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# Clean up caches
RUN rm -rf /root/.npm /root/.cache /tmp/*

# Smoke tests
RUN set -eux; \
    php --version; \
    composer --version; \
    node --version; \
    npm --version; \
    npx --version; \
    php -r 'foreach (["gd", "intl", "pdo_pgsql", "pgsql", "xsl", "zip", "pcntl", "bcmath", "shmop", "sockets", "redis", "rdkafka"] as $ext) { if (!extension_loaded($ext)) { fwrite(STDERR, "Missing extension: {$ext}\n"); exit(1); } }'

COPY --from=certs Russian_Trusted_*.cer /tmp/

RUN for f in /tmp/Russian_Trusted_*.cer; do \
        name="$(basename "${f%.cer}")"; \
        if openssl x509 -in "$f" -noout >/dev/null 2>&1; then \
            openssl x509 -in "$f" \
                -out "/usr/local/share/ca-certificates/${name}.crt"; \
        else \
            openssl x509 -inform DER -in "$f" \
                -out "/usr/local/share/ca-certificates/${name}.crt"; \
        fi; \
    done \
    && update-ca-certificates \
    && rm -f /tmp/Russian_Trusted_*.cer

WORKDIR /app

ENV COMPOSER_ALLOW_SUPERUSER=1

# EXAMPLE:
# docker run --rm \
#     --user "$(id -u):$(id -g)" \
#     --env HOME=/tmp \
#     --env COMPOSER_HOME=/tmp/composer \
#     --env npm_config_cache=/tmp/npm \
#     -v "$PWD:/app" \
#     image \
#     composer install

# docker run --rm \
#     --user "$(id -u):$(id -g)" \
#     --env HOME=/tmp \
#     --env npm_config_cache=/tmp/npm \
#     -v "$PWD:/app" \
#     image \
#     npm install
