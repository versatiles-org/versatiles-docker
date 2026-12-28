# syntax=docker/dockerfile:1

###############################################################################
# ⚙️  Builder: versatiles with the feature `styles`
###############################################################################

# The released binaries don't have this feature, because it adds a JavaScript
# engine (versatiles-rs#366), so this image compiles its own. The binary is
# static (musl), so other images can copy /app/versatiles from this one.
FROM rust:1-alpine AS builder
SHELL ["/bin/ash", "-eo", "pipefail", "-c"]
RUN apk add --no-cache cargo-auditable git musl-dev
# The release to build, like the other images. It also keys the build cache,
# so a new release is never served from an older build.
ARG VERSATILES_VERSION
# In its own step, since it takes over a minute: cargo also loads GDAL's sources,
# although they aren't compiled here.
# RUSTUP_TOOLCHAIN: the image's own Rust, instead of downloading the "stable"
# that rust-toolchain.toml asks for.
RUN \
  git clone --depth 1 --branch "${VERSATILES_VERSION:?}" https://github.com/versatiles-org/versatiles-rs.git /src; \
  cd /src; \
  RUSTUP_TOOLCHAIN="$RUST_VERSION" cargo fetch --locked
# `cargo auditable` lists the crates in the binary, as in the released ones, so
# that scan-images.yml finds a vulnerable one.
# --target, although it is the default one: without it, RUSTFLAGS would also
# apply to the procedural macros, which can't be static.
RUN \
  cd /src; \
  export RUSTUP_TOOLCHAIN="$RUST_VERSION" RUSTFLAGS="-C target-feature=+crt-static"; \
  target="$(uname -m)-unknown-linux-musl"; \
  cargo auditable build --release --locked --target "$target" -p versatiles --bin versatiles -F styles; \
  mkdir -p /out; \
  mv "target/$target/release/versatiles" /out/versatiles
# Fail here if it isn't static, instead of in an image that copies it.
RUN readelf -d /out/versatiles >/tmp/dynamic; if grep NEEDED /tmp/dynamic; then exit 1; fi

###############################################################################
# 🚀 Runtime
###############################################################################

FROM alpine:3.25 AS versatiles-server
LABEL maintainer="Michael Kreil <versatiles@michael-kreil.de>"
LABEL org.opencontainers.image.source="https://github.com/versatiles-org/versatiles-docker"
# BUILD_DATE changes daily, so this upgrade isn't reused from the cache.
# See BUILD_DATE in scripts/utils.sh.
ARG BUILD_DATE
RUN apk upgrade --no-cache && apk add --no-cache tini
COPY --from=builder --chmod=0755 --chown=root /out/versatiles /app/
WORKDIR /data
ENV PATH="$PATH:/app"
# The id of `vs` in versatiles-nginx, as in versatiles-frontend. As a number,
# since Kubernetes' runAsNonRoot accepts only numbers.
USER 10001:10001
ENTRYPOINT ["/sbin/tini", "--", "/app/versatiles", "serve"]
