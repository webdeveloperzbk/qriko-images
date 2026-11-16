ARG NODE_VER=24.22.0

FROM node:${NODE_VER}-alpine3.24

ARG NODE_VER
LABEL name="ghcr.io/webdeveloperzbk/menufolio-hmr-local:${NODE_VER}-alpine3.24"

RUN apk add --no-cache su-exec

ENV NODE_ENV=development
WORKDIR /var/www/app

COPY --chmod=755 docker-entrypoint.sh /menufolio-entrypoint.sh

HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 \
    CMD wget -q -T 3 -O /dev/null --header='Host: menufolio-local.ru' http://127.0.0.1:5173/@vite/client

ENTRYPOINT ["/menufolio-entrypoint.sh"]
CMD ["npm", "run", "dev", "--", "--mode", "hmr"]
