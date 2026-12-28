#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

# Load shared helpers
# shellcheck source=./scripts/utils.sh
source ./scripts/utils.sh
# shellcheck source=./scripts/test_utils.sh
source ./scripts/test_utils.sh
parse_arguments "$@"
# Variables from utils.sh: needs_push, needs_testing
VER=$(fetch_release_tag)
# Build the tag we publish under, so the layer cache cannot serve a stale build
# and a commit on main after the release cannot slip in.
BUILD_ARGS="--build-arg VERSATILES_VERSION=$VER"
NAME="versatiles-server"

echo "👷 Building $NAME Docker images for version $VER"

###############################################################################
# 1. Host‑arch build (loaded into local Docker for testing)
###############################################################################
if { ! $needs_push && ! $needs_push_arch && ! $needs_merge; } || $needs_testing; then
    echo "👷 Building images"
    build_load_image versatiles-server "$NAME" latest "./versatiles-server/Dockerfile"
fi

###############################################################################
# 2. Optional smoke‑tests
###############################################################################
if $needs_testing; then
    echo "🧪 Running smoke-tests"

    IMAGE="$NAME:latest"
    TEST_DIR=$(readlink -f "./testdata/")
    # Never requested: the tests ask the container for the same paths.
    BASE_URL="https://maps.example.org"

    echo "  🧪 Contract: $IMAGE"
    assert_image_config "$IMAGE" '["/sbin/tini","--","/app/versatiles","serve"]' "/data"
    assert_path_appends_app "$IMAGE"
    assert_binary_resolves "$IMAGE" versatiles /app/versatiles
    assert_eq "$IMAGE: user" "$(docker inspect "$IMAGE" --format '{{.Config.User}}')" "10001:10001"
    assert_eq "$IMAGE: --version" "$(docker run --rm --entrypoint versatiles "$IMAGE" --version)" "versatiles ${VER#v}"

    # The command from the README. Read-only, since the image promises to need
    # no writable volume.
    echo "  🧪 Styles: $IMAGE"
    trap stop_container EXIT # also when an assertion fails
    start_http_container "$IMAGE" --read-only -v "$TEST_DIR":/data:ro -- \
        --styles-base-url "$BASE_URL" \
        --static "https://github.com/versatiles-org/versatiles-frontend/releases/latest/download/frontend.br.tar.gz" \
        "[osm-vector]chioggia.versatiles"
    wait_for_http "http://127.0.0.1:${HOST_PORT}/" 90

    WORK=$(mktemp -d)

    # load <absolute url> <file>: fetches it from the container
    load() {
        local url="$1"
        [[ "$url" == "$BASE_URL"/* ]] || _fail "$IMAGE: URL starts with $BASE_URL" "actual: '$url'"
        curl -sf --compressed "http://127.0.0.1:${HOST_PORT}${url#"$BASE_URL"}" -o "$2" || {
            docker logs "$CONTAINER_ID" >&2 || true
            _fail "$IMAGE: loads $url"
        }
        [[ -s "$2" ]] || _fail "$IMAGE: $url isn't empty"
        _pass "$IMAGE: loads ${url#"$BASE_URL"}"
    }

    load "$BASE_URL/styles/index.json" "$WORK/index.json"
    load "$BASE_URL/styles/colorful.de.json" "$WORK/style.json"
    STYLE="$WORK/style.json"

    # Without any of these, the loops below would test nothing.
    assert_eq "$IMAGE: the style has sources, icons, fonts and layers" \
        "$(jq '[.sources, .sprite, .glyphs, .layers] | all(. != null and length > 0)' "$STYLE")" "true"

    # Every URL in the style: all tile sources, icons and fonts.
    while read -r url; do
        # A tile that chioggia.versatiles has
        load "$(sed 's/{z}/14/; s/{x}/8750/; s/{y}/5880/' <<<"$url")" "$WORK/tile"
    done < <(jq -r '.sources[].tiles[]' "$STYLE")
    while read -r url; do
        for suffix in .json .png @2x.json @2x.png; do load "$url$suffix" "$WORK/sprite"; done
    done < <(jq -r '.sprite | if type == "string" then . else .[].url end' "$STYLE")
    glyphs=$(jq -r '.glyphs' "$STYLE")
    while read -r font; do
        url="${glyphs/\{fontstack\}/$font}"
        load "${url/\{range\}/0-255}" "$WORK/glyphs"
    done < <(jq -r '[.layers[].layout["text-font"]? // empty | .[] | strings] | unique[]' "$STYLE")

    # Nothing else in the style may be a URL that wasn't loaded above. Links
    # to the licence and in the attribution don't count.
    others=$(jq -r 'del(.sources[].tiles, .sources[].attribution, .sprite, .glyphs, .metadata.license) | [.. | strings | select(test("://"))] | join(" ")' "$STYLE")
    assert_eq "$IMAGE: no other URL in the style" "$others" ""

    uids=$(docker top "$CONTAINER_ID" -o pid,uid | awk 'NR > 1 { print $2 }' | sort -u)
    assert_eq "$IMAGE: all processes run as" "$uids" "10001"
    stop_container

    test_shutdown_time "$IMAGE" 1000 chioggia.versatiles

    print_test_summary
fi

###############################################################################
# 3. Optional multi‑arch push
###############################################################################
# Single-job multi-arch push. Kept for local use; CI uses the split path below,
# which avoids emulating the non-host architecture under QEMU.
if $needs_push; then
    echo "🚀 Building and pushing multi-arch image …"
    build_push_image versatiles-server "$NAME" "latest,$VER" "./versatiles-server/Dockerfile"
    update_docker_description versatiles-server
fi

###############################################################################
# 4. Split release path — one architecture per native runner, then merge
###############################################################################
# Phase 1: build this machine's architecture and push it untagged, by digest.
if $needs_push_arch; then
    digest=$(build_push_digest versatiles-server "$NAME" "./versatiles-server/Dockerfile")
    echo "$digest"
    # Hand the digest to the merge job when running under GitHub Actions.
    if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
        echo "digest=$digest" >>"$GITHUB_OUTPUT"
    fi
fi

# Phase 2: assemble the per-architecture digests into the tagged manifest.
# Digests arrive space-separated in $MERGE_DIGESTS.
if $needs_merge; then
    echo "🧩 Merging per-architecture digests …"
    # shellcheck disable=SC2086
    merge_manifest "$NAME" "latest,$VER" ${MERGE_DIGESTS:-}
    update_docker_description versatiles-server
fi
