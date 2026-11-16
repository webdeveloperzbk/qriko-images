ARG NODE_VER=24.22.0

FROM node:${NODE_VER}-alpine3.24

ARG NODE_VER
LABEL name="ghcr.io/webdeveloperzbk/menufolio-frontend-ssr:${NODE_VER}"

ENV NODE_ENV=production
WORKDIR /var/www/app
USER 2048:2048

HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
    CMD ["node", "--input-type=module", "-e", "const response = await fetch('http://127.0.0.1:13714/health'); if (!response.ok) process.exit(1);"]

ENTRYPOINT ["node"]
CMD ["bootstrap/ssr/ssr.js"]
