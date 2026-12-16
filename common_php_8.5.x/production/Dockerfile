ARG VERSION=8.5.13-alpine3.25

ARG BASE_IMAGE=ghcr.io/webdeveloperzbk/qriko-php-cli-base-production:${VERSION}

FROM ${BASE_IMAGE}

ARG SERVICE_NAME
ARG VERSION
ARG SRC_CONTAINER
ARG LISTEN_PORT

LABEL name="ghcr.io/webdeveloperzbk/qriko-${SERVICE_NAME}-production:${VERSION}"

COPY php.ini /usr/local/etc/php/php.ini
COPY --from=php-services --chmod=755 healthcheck.sh /healthcheck.sh
COPY --from=php-services --chmod=755 start.sh /docker-entrypoint.sh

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
    chown 2048:2048 /var/log/php /var/cache/php /var/run/php

ENV SRC_CONTAINER=${SRC_CONTAINER}
ENV OCTANE_STATE_FILE=/var/run/php/octane-server-state.json
ENV LISTEN_PORT=${LISTEN_PORT}
ENV ROADRUNNER_FILE_NAME=.rr.yaml

WORKDIR ${SRC_CONTAINER}
USER 2048:2048

EXPOSE ${LISTEN_PORT}

HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 \
    CMD ["/healthcheck.sh"]

ENTRYPOINT ["/docker-entrypoint.sh"]
