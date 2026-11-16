ARG VERSION=8.5.12-node24.22.0-alpine3.24-xdebug

FROM ghcr.io/webdeveloperzbk/menufolio-php-cli-base-local:${VERSION}

ARG SERVICE_NAME
ARG VERSION
ARG SRC_CONTAINER
ARG LISTEN_PORT

LABEL name="ghcr.io/webdeveloperzbk/menufolio-${SERVICE_NAME}-local:${VERSION}"

COPY php.ini /usr/local/etc/php/php.ini.template
COPY laravel_queue_payments /etc/init.d/laravel_queue_payments.template
COPY laravel_queue_interactive /etc/init.d/laravel_queue_interactive.template
COPY laravel_queue_files /etc/init.d/laravel_queue_files.template
COPY laravel_queue_default /etc/init.d/laravel_queue_default.template
COPY laravel_queue_mailing /etc/init.d/laravel_queue_mailing.template
COPY laravel_queue_wss /etc/init.d/laravel_queue_wss.template
COPY laravel_kafka /etc/init.d/laravel_kafka.template
COPY laravel_reverb /etc/init.d/laravel_reverb.template
COPY laravel_scheduler /etc/init.d/laravel_scheduler.template
COPY crontab /etc/cron.d/cron.template
COPY docker-entrypoint.sh /docker-entrypoint.sh
COPY healthcheck.sh /healthcheck.sh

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

RUN chmod +x /docker-entrypoint.sh /healthcheck.sh && \
    mkdir -p "${SRC_CONTAINER}" /var/log/php /var/cache/php /var/run/php && \
    chmod 755 /var/log/php /var/cache/php /var/run/php

ENV SRC_CONTAINER=${SRC_CONTAINER}
ENV LISTEN_PORT=${LISTEN_PORT}
ENV ROADRUNNER_FILE_NAME=.rr.local.yaml

WORKDIR ${SRC_CONTAINER}

EXPOSE ${LISTEN_PORT}

HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 \
    CMD ["/healthcheck.sh"]

ENTRYPOINT ["/docker-entrypoint.sh"]
