# syntax=docker/dockerfile:1

###############################################################################
## ─────────────────────────────  builders  ───────────────────────────────── ##
###############################################################################

FROM --platform=$BUILDPLATFORM curlimages/curl:8.24.0 AS builder-frontend
ARG TARGETPLATFORM
WORKDIR /app
SHELL ["/bin/ash", "-eo", "pipefail", "-c"]
ARG FRONTEND_VERSION
RUN curl -sL "https://github.com/versatiles-org/versatiles-frontend/releases/download/${FRONTEND_VERSION}/frontend-dev.br.tar.gz" | gzip -d >frontend-dev.br.tar

FROM --platform=$BUILDPLATFORM curlimages/curl:8.24.0 AS builder-versatiles
ARG TARGETPLATFORM
WORKDIR /app
COPY ./scripts/download_versatiles_binary.sh .

# ---- musl builder (for Alpine/Scratch) -------------------------------------
FROM --platform=$BUILDPLATFORM builder-versatiles AS builder-versatiles-musl
ARG VERSATILES_VERSION
RUN ./download_versatiles_binary.sh "${TARGETPLATFORM}-musl" "${VERSATILES_VERSION}"

# ---- glibc/gnu builder (for Debian) ----------------------------------------
FROM --platform=$BUILDPLATFORM builder-versatiles AS builder-versatiles-gnu
ARG VERSATILES_VERSION
RUN ./download_versatiles_binary.sh "${TARGETPLATFORM}-gnu" "${VERSATILES_VERSION}"

###############################################################################
## ─────────────────────────────  runtimes  ──────────────────────────────── ##
###############################################################################

# All three run as 10001, the id of `vs` in versatiles-nginx. As a number, since
# scratch has no user names and Kubernetes' runAsNonRoot accepts only numbers.

# ==== 1. Alpine (musl) =======================================================
FROM alpine:3.25 AS versatiles-alpine
LABEL maintainer="Michael Kreil <versatiles@michael-kreil.de>"
LABEL org.opencontainers.image.source="https://github.com/versatiles-org/versatiles-docker"
# BUILD_DATE changes daily, so this upgrade isn't reused from the cache.
# See BUILD_DATE in scripts/utils.sh.
ARG BUILD_DATE
RUN apk upgrade --no-cache && apk add --no-cache tini
COPY --from=builder-versatiles-musl --chmod=0755 --chown=root /app/versatiles /app/
COPY --from=builder-frontend /app/frontend-dev.br.tar /app/
WORKDIR /data
ENV PATH="$PATH:/app"
USER 10001:10001
ENTRYPOINT ["/sbin/tini", "--", "/app/versatiles", "serve", "--static", "/app/frontend-dev.br.tar", "--immutable", "assets/lib/*@*/**"]

# ==== 2. Scratch (static musl) ==============================================
FROM scratch AS versatiles-scratch
LABEL maintainer="Michael Kreil <versatiles@michael-kreil.de>"
LABEL org.opencontainers.image.source="https://github.com/versatiles-org/versatiles-docker"
COPY --from=builder-versatiles-musl --chmod=0755 /app/versatiles /app/
COPY --from=builder-frontend /app/frontend-dev.br.tar /app/
WORKDIR /data
ENV PATH="$PATH:/app"
USER 10001:10001
ENTRYPOINT ["/app/versatiles", "serve", "--static", "/app/frontend-dev.br.tar", "--immutable", "assets/lib/*@*/**"]

# ==== 3. Debian slim (glibc) =================================================
FROM debian:13-slim AS versatiles-debian
LABEL maintainer="Michael Kreil <versatiles@michael-kreil.de>"
LABEL org.opencontainers.image.source="https://github.com/versatiles-org/versatiles-docker"
# BUILD_DATE changes daily, so this upgrade isn't reused from the cache.
# See BUILD_DATE in scripts/utils.sh.
ARG BUILD_DATE
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends tini && \
    rm -rf /var/lib/apt/lists/*
COPY --from=builder-versatiles-gnu --chmod=0755 --chown=root /app/versatiles /app/
COPY --from=builder-frontend /app/frontend-dev.br.tar /app/
WORKDIR /data
ENV PATH="$PATH:/app"
USER 10001:10001
ENTRYPOINT ["/usr/bin/tini", "--", "/app/versatiles", "serve", "--static", "/app/frontend-dev.br.tar", "--immutable", "assets/lib/*@*/**"]
