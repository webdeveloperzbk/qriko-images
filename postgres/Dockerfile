ARG POSTGRES_IMAGE=postgres:19.0-alpine3.25
FROM ${POSTGRES_IMAGE} AS postgres-base

FROM postgres-base AS build
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
# PGXS использует те же Clang и LLVM, которыми собран сервер.
RUN read -r -a llvm_deps <<< "${DOCKER_PG_LLVM_DEPS:?}" \
    && apk add --no-cache \
        "${llvm_deps[@]}" build-base curl file perl pkgconf scanelf \
        geos-dev gmp-dev json-c-dev libxml2-dev proj-dev protobuf-c-dev

ARG POSTGIS_VER=3.7.0
ARG POSTGIS_SHA256
WORKDIR /usr/src/postgis
# В PostGIS 3.7.0 два задания utils одновременно создают и удаляют topology.sql.tmp.
# Выполняем их последовательно, сохраняя параллельную компиляцию модулей.
RUN curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
        -o /tmp/postgis.tar.gz "https://download.osgeo.org/postgis/source/postgis-${POSTGIS_VER}.tar.gz" \
    && echo "${POSTGIS_SHA256}  /tmp/postgis.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/postgis.tar.gz --strip-components=1 \
    && ./configure --with-pgconfig=/usr/local/bin/pg_config \
        --without-raster --without-topology --without-sfcgal \
    && printf '\n.NOTPARALLEL:\n' >> utils/Makefile \
    && make -j"$(nproc)" \
    && make DESTDIR=/out install \
    && scanelf --needed --nobanner --format '%n#p' /out/usr/local/lib/postgresql/postgis-*.so \
        | tr ',' '\n' | sort -u | sed 's/^/so:/' > /out/runtime-deps \
    && test -s /out/runtime-deps

FROM postgres-base
# Как в базовом PostgreSQL, ставим библиотеки, с которыми связан модуль этой архитектуры.
RUN --mount=type=bind,from=build,source=/out/runtime-deps,target=/tmp/runtime-deps \
    xargs apk add --no-cache --virtual .postgis-rundeps < /tmp/runtime-deps \
    && test -s /usr/share/proj/proj.db

COPY --from=build /out/usr/local/lib/postgresql/ /usr/local/lib/postgresql/
COPY --from=build /out/usr/local/share/postgresql/extension/ /usr/local/share/postgresql/extension/
COPY --chmod=644 init.sql /docker-entrypoint-initdb.d/10-qriko.sql
