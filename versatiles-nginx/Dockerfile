# syntax=docker/dockerfile:1

# ---------- versatiles ----------
# From versatiles-server, as the released binaries can't build styles. Its tag
# has to exist first, so release.yml builds that image before this one.
ARG VERSATILES_VERSION=latest
FROM versatiles/versatiles-server:${VERSATILES_VERSION} AS server

# ---------- runtime stage ----------
FROM alpine:3.25 AS versatiles-nginx
LABEL maintainer="Michael Kreil <versatiles@michael-kreil.de>"
LABEL org.opencontainers.image.source="https://github.com/versatiles-org/versatiles-docker"

ENV UID=10001 GID=10001 \
    BBOX="" \
    HTTP_ONLY="" \
    DOMAIN="" \
    EMAIL="" \
    FRONTEND="" \
    FRONTEND_VERSION="" \
    PUBLIC_URL="" \
    STYLES="" \
    TILE_SOURCES="" \
    CACHE_SIZE_KEYS="" \
    CACHE_SIZE_MAX="" \
    PATH="/scripts:$PATH"

# core packages. BUILD_DATE changes daily, so this upgrade isn't reused from
# the cache. See BUILD_DATE in scripts/utils.sh.
ARG BUILD_DATE
RUN apk upgrade --no-cache && \
    apk add --no-cache bash certbot certbot-nginx curl gzip nginx openssl su-exec tini tzdata && \
    mkdir -p /var/cache/nginx /etc/nginx/templates /data && \
    addgroup -g "$GID" vs && adduser -D -s /sbin/nologin -G vs -u "$UID" vs && \
    install -d -o vs -g vs /etc/versatiles

# copy VersaTiles binary
COPY --from=server /app/versatiles /usr/local/bin/versatiles

# copy entrypoint
COPY ./versatiles-nginx/scripts/*.sh /scripts/
RUN chmod +x /scripts/*.sh

VOLUME ["/data"]
EXPOSE 80 443

HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD ["curl", "-f", "http://127.0.0.1:8090/_nginx_status"]

ENTRYPOINT ["/sbin/tini","--","entrypoint.sh"]
