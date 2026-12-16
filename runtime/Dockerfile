ARG PHP_VER=8.5.13
ARG NODE_VER=26.15.0
ARG COMPOSER_VER=2.11.4

FROM node:${NODE_VER}-alpine3.25 AS node

FROM composer:${COMPOSER_VER} AS composer

FROM php:${PHP_VER}-cli-alpine3.25

ARG PIE_VER=1.6.4
ARG PIE_SHA256
ARG REDIS_VER=6.3.0

RUN --mount=type=bind,from=php-extensions,target=/build-php \
    sh -eu /build-php/install.sh

RUN apk add --no-cache libatomic libstdc++ unzip git && \
    git config --system --add safe.directory /app && \
    git config --system --add safe.directory /workspace && \
    git config --system --add safe.directory /var/www/app

COPY --from=composer /usr/bin/composer /usr/local/bin/composer
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/npm

# Create symbolic links - matching official image structure
RUN ln -s /usr/local/bin/node /usr/local/bin/nodejs && \
    ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm && \
    ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

RUN php --version && composer --version && node --version && npm --version && npx --version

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
