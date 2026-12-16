ARG VERSION=8.5.13-node26.15.0-alpine3.25

ARG BASE_IMAGE=ghcr.io/webdeveloperzbk/qriko-php-cli-base-local:${VERSION}

FROM ${BASE_IMAGE}

ARG SERVICE_NAME
ARG VERSION
ARG SRC_CONTAINER
ARG LISTEN_PORT

LABEL name="ghcr.io/webdeveloperzbk/qriko-${SERVICE_NAME}-local:${VERSION}"

COPY php.ini /usr/local/etc/php/php.ini.template
COPY --from=php-services --chmod=755 healthcheck.sh /healthcheck.sh
COPY --from=php-services --chmod=755 start.sh /start.sh
COPY --chmod=755 docker-entrypoint.sh /docker-entrypoint.sh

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

RUN mkdir -p "${SRC_CONTAINER}" /var/log/php /var/cache/php /var/run/php && \
    chmod 755 /var/log/php /var/cache/php /var/run/php

ENV SRC_CONTAINER=${SRC_CONTAINER}
ENV OCTANE_STATE_FILE=/var/run/php/octane-server-state.json
ENV LISTEN_PORT=${LISTEN_PORT}
ENV OCTANE_WATCH=true
ENV ROADRUNNER_FILE_NAME=.rr.local.yaml

WORKDIR ${SRC_CONTAINER}

EXPOSE ${LISTEN_PORT}

HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 \
    CMD exec su-exec "${USER_ID:-82}:${GROUP_ID:-82}" /healthcheck.sh

ENTRYPOINT ["/docker-entrypoint.sh"]
