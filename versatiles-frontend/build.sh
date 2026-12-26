#!/usr/bin/env bash
# Build script for the "versatiles-frontend" image family.
#
#  Flow:
#    1. Always build single‑arch (host) images so we can smoke‑test them locally
#       *unless* the user passed --push without --testing.
#    2. Optionally run the tests (‒-test / ‒-testing).
#    3. Optionally build + push the multi‑arch images (‒-push).
#
#  Flags are parsed by utils.sh → parse_arguments().
#
set -euo pipefail
cd "$(dirname "$0")/.."

# ── Shared helpers ───────────────────────────────────────────────────────────
# shellcheck source=./scripts/utils.sh
source ./scripts/utils.sh
# shellcheck source=./scripts/test_utils.sh
source ./scripts/test_utils.sh
parse_arguments "$@"
# Variables from utils.sh: needs_push, needs_testing
VER=$(fetch_release_tag)
VER_FE=$(fetch_release_tag "versatiles-org/versatiles-frontend")
# Pin both downloads: the binary to the tag we publish under, and the frontend
# tarball to its own release. Both used moving /releases/latest/ URLs, which
# left the layer cache free to serve stale artifacts indefinitely.
BUILD_ARGS="--build-arg VERSATILES_VERSION=$VER --build-arg FRONTEND_VERSION=$VER_FE"
NAME="versatiles-frontend"

echo "👷 Building $NAME Docker images for version $VER"

###############################################################################
# 1. Host‑arch build (loaded into local Docker for testing)
###############################################################################
if ! $needs_push || $needs_testing; then
    echo "👷 Building images"
    build_load_image versatiles-debian "$NAME" debian "./versatiles-frontend/Dockerfile"
    build_load_image versatiles-alpine "$NAME" alpine "./versatiles-frontend/Dockerfile"
    build_load_image versatiles-scratch "$NAME" scratch "./versatiles-frontend/Dockerfile"
fi

###############################################################################
# 2. Optional smoke‑tests
###############################################################################
if $needs_testing; then
    echo "🧪 Running smoke-tests"

    TEST_DIR=$(readlink -f "./testdata/")

    # scratch has no shell, so skip the shell-dependent checks there.
    assert_file_in_image_if_shell() {
        case "$1" in
        *:scratch) return 0 ;;
        esac
        assert_file_in_image "$1" /app/frontend-dev.br.tar -f
        assert_binary_resolves "$1" versatiles /app/versatiles
    }

    # Contract checks (see issue #47). The frontend entrypoint bakes in
    # `serve --static`, so everything after the image name is a tile source —
    # that is exactly what broke the documented quick-start command.
    test_contract() {
        local image="$1" entrypoint="$2"
        echo "  🧪 Contract: $image"
        assert_image_config "$image" "$entrypoint" "/data"
        assert_path_appends_app "$image"
        assert_eq "$image: user" "$(docker inspect "$image" --format '{{.Config.User}}')" "10001:10001"
        assert_file_in_image_if_shell "$image"
    }

    # The versioned maplibre-gl folder of the bundled frontend, such as
    # assets/lib/maplibre-gl@6.19.0. Listed on the host, since scratch has no tar.
    cid=$(docker create "$NAME:debian")
    lib_dir=$(docker cp "$cid:/app/frontend-dev.br.tar" - | tar -xOf - | tar -tf - |
        grep -o '^assets/lib/maplibre-gl@[^/]*' | sort -u)
    docker rm "$cid" >/dev/null
    [[ -n "$lib_dir" ]] || _fail "no versioned maplibre-gl folder in frontend-dev.br.tar"

    cache_control() { # cache_control <path>: the Cache-Control header of a response
        curl -s -o /dev/null -D - "http://127.0.0.1:${HOST_PORT}$1" |
            tr -d '\r' | awk 'tolower($0) ~ /^cache-control: / { sub(/^[^:]*: /, ""); print }'
    }

    test_image() {
        local image="$1" tile_path tile_size versioned unversioned uids
        echo "  🧪 Testing: $image"

        start_http_container "$image" -v "$TEST_DIR":/data:ro -- chioggia.versatiles
        wait_for_http "http://127.0.0.1:${HOST_PORT}/" 90

        tile_path="$(mktemp -d)/tile.pbf"
        curl -sf "http://127.0.0.1:${HOST_PORT}/tiles/chioggia/14/8750/5880" -o "$tile_path" || {
            docker logs "$CONTAINER_ID" >&2 || true
            stop_container
            echo "    ❌ $image: failed to download tile" >&2
            exit 1
        }
        versioned=$(cache_control "/$lib_dir/maplibre-gl.css")
        unversioned=$(cache_control /assets/lib/maplibre-gl/maplibre-gl.css)
        # From outside the container, since scratch has no ps.
        uids=$(docker top "$CONTAINER_ID" -o pid,uid | awk 'NR > 1 { print $2 }' | sort -u)
        stop_container

        tile_size=$(wc -c <"$tile_path" | tr -d ' ')
        assert_eq "$image: tile size" "$tile_size" "48679"
        assert_eq "$image: all processes run as" "$uids" "10001"
        # The entrypoint's --immutable: versioned libraries for a year,
        # unversioned ones revalidated.
        assert_eq "$image: versioned library Cache-Control" "$versioned" "public, max-age=31536000, immutable"
        assert_eq "$image: unversioned library Cache-Control" "$unversioned" "no-cache"
    }

    test_contract "$NAME:debian"  '["/usr/bin/tini","--","/app/versatiles","serve","--static","/app/frontend-dev.br.tar","--immutable","assets/lib/*@*/**"]'
    test_contract "$NAME:alpine"  '["/sbin/tini","--","/app/versatiles","serve","--static","/app/frontend-dev.br.tar","--immutable","assets/lib/*@*/**"]'
    test_contract "$NAME:scratch" '["/app/versatiles","serve","--static","/app/frontend-dev.br.tar","--immutable","assets/lib/*@*/**"]'

    test_image "$NAME:debian"
    # NB: no `serve` argument — the entrypoint already supplies it. Passing one
    # made the container exit instantly, so this test used to pass vacuously.
    test_shutdown_time "$NAME:debian" 1000 chioggia.versatiles

    test_image "$NAME:alpine"
    test_shutdown_time "$NAME:alpine" 1000 chioggia.versatiles

    test_image "$NAME:scratch"

    print_test_summary
fi

###############################################################################
# 3. Optional multi‑arch push
###############################################################################
if $needs_push; then
    echo "🚀 Building and pushing images to Docker Hub"
    # The `latest-*` tags are deprecated aliases kept only so old pulls do not
    # silently serve a stale image; see issue #47. Prefer alpine/debian/scratch.
    build_push_image versatiles-debian "$NAME" "debian,$VER-debian,latest-debian" "./versatiles-frontend/Dockerfile"
    build_push_image versatiles-alpine "$NAME" "alpine,$VER-alpine,latest,$VER,latest-alpine" "./versatiles-frontend/Dockerfile"
    build_push_image versatiles-scratch "$NAME" "scratch,$VER-scratch,latest-scratch" "./versatiles-frontend/Dockerfile"

    update_docker_description versatiles-frontend
fi
