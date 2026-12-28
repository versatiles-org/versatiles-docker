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
# Take the binary from the versatiles-server image with the tag we publish
# under, so the version inside always matches the tag.
BUILD_ARGS="--build-arg VERSATILES_VERSION=$VER"
NAME="versatiles-nginx"

echo "👷 Building $NAME Docker images for version $VER"

###############################################################################
# 1. Host‑arch build (loaded into local Docker for testing)
###############################################################################
if ! $needs_push || $needs_testing; then
    echo "👷 Building images"
    # Resolve build arguments for local / push modes later
    build_load_image versatiles-nginx "$NAME" latest "./versatiles-nginx/Dockerfile"
fi

###############################################################################
# 2. Optional smoke‑tests
###############################################################################
if $needs_testing; then
    echo "🧪 Running smoke-tests"

    # Contract (see issue #47). Both the entrypoint and the versatiles binary are
    # resolved by name here — entrypoint.sh from /scripts, versatiles from
    # /usr/local/bin — so PATH is load-bearing for this image.
    echo "  🧪 Contract: $NAME:latest"
    # NB: the runtime stage sets no WORKDIR (the /app one belongs to the
    # builder), so the working directory is the default "/".
    assert_image_config "$NAME:latest" '["/sbin/tini","--","entrypoint.sh"]' "/"
    assert_binary_resolves "$NAME:latest" entrypoint.sh /scripts/entrypoint.sh
    assert_binary_resolves "$NAME:latest" versatiles /usr/local/bin/versatiles

    result=$(docker run --rm "$NAME:latest" 2>&1 || true)
    assert_contains "$NAME: FRONTEND is required" "$result" \
        "'FRONTEND' is required (Allowed: standard|dev|min|tiny|blank|none)"

    result=$(docker run --rm -e "FRONTEND=min" "$NAME:latest" 2>&1 || true)
    assert_contains "$NAME: TILE_SOURCES is required" "$result" "'TILE_SOURCES' is required"

    # Tile names. The frontends load /tiles/osm-vector/, so a dated file and a
    # file under an old dataset name are served under the dataset's name, and
    # under the name derived from the file as before. Port 8080 is versatiles
    # itself, behind nginx.
    # Frontend updates (#62), with fetch_frontend.sh on its own. Each case has
    # its own folder in DATA_DIR as /data, and keeps the script's log there.
    echo "  🧪 Frontend updates: $NAME:latest"
    DATA_DIR=$(mktemp -d)
    fetch_frontend() { # fetch_frontend <dir> [docker run options…]
        local dir="$1"
        shift
        docker run --rm "$@" -v "$dir:/data" -e FRONTEND=tiny \
            --entrypoint /scripts/fetch_frontend.sh "$NAME:latest" 2>"$dir/log"
    }
    bundle=frontend/frontend-tiny.br.tar
    latest=$(curl -sfI -o /dev/null -w '%{redirect_url}' https://github.com/versatiles-org/versatiles-frontend/releases/latest)
    latest=${latest##*/}

    dir="$DATA_DIR/offline"
    mkdir -p "$dir/frontend"
    echo "fake" >"$dir/$bundle"
    echo "v0.0.0-old" >"$dir/$bundle.version"
    output=$(fetch_frontend "$dir" --network none) || output="failed"
    assert_eq "$NAME: offline, outdated frontend served" "$output" "--static /data/$bundle"
    assert_eq "$NAME: offline, outdated frontend kept" "$(cat "$dir/$bundle")" "fake"
    assert_contains "$NAME: offline, warning" "$(cat "$dir/log")" "Keeping the frontend from v0.0.0-old."

    dir="$DATA_DIR/offline-empty"
    mkdir -p "$dir"
    output=$(fetch_frontend "$dir" --network none) || output="failed"
    assert_eq "$NAME: offline, no frontend fails" "$output" "failed"
    assert_contains "$NAME: offline, no frontend error" "$(cat "$dir/log")" "No frontend to fall back to."

    # A frontend without a tag file, as downloaded before #62, counts as outdated.
    dir="$DATA_DIR/update"
    mkdir -p "$dir/frontend"
    echo "fake" >"$dir/$bundle"
    fetch_frontend "$dir" >/dev/null
    assert_eq "$NAME: outdated frontend, tag of latest stored" "$(cat "$dir/$bundle.version")" "$latest"
    assert_min_size "$NAME: outdated frontend replaced" "$dir/$bundle" 1000000
    fetch_frontend "$dir" >/dev/null
    if [[ "$(cat "$dir/log")" == *Downloading* ]]; then
        _fail "$NAME: current frontend not downloaded again" "$(cat "$dir/log")"
    fi
    _pass "$NAME: current frontend not downloaded again"
    frontend_dir="$dir/frontend" # the latest tiny frontend, for the tests below

    # Map styles, with styles.sh on its own. It finds the fonts and icons in the
    # static files, here in the frontend from above.
    echo "  🧪 Settings for the styles: $NAME:latest"
    styles() { # styles [docker run options…]: prints the arguments for versatiles
        docker run --rm -i -v "$frontend_dir:/data/frontend:ro" -e "DOMAIN=example.com, www.example.com" "$@" \
            --entrypoint /scripts/styles.sh "$NAME:latest" --static "/data/$bundle" -c /etc/versatiles/tiles.yaml \
            2>"$DATA_DIR/styles.log" || echo "failed"
    }
    assert_eq "$NAME: styles on, with the first domain" "$(styles </dev/null)" "--styles-base-url https://example.com"
    assert_eq "$NAME: styles with HTTP_ONLY" "$(styles -e HTTP_ONLY=1 </dev/null)" "--styles-base-url http://example.com"
    assert_contains "$NAME: styles with HTTP_ONLY, warning" "$(cat "$DATA_DIR/styles.log")" "set PUBLIC_URL"
    assert_eq "$NAME: styles with PUBLIC_URL" "$(styles -e HTTP_ONLY=1 -e PUBLIC_URL=https://example.org/maps </dev/null)" \
        "--styles-base-url https://example.org/maps"
    assert_eq "$NAME: PUBLIC_URL without https:// fails" "$(styles -e PUBLIC_URL=example.org </dev/null)" "failed"
    assert_eq "$NAME: STYLES=none" "$(styles -e STYLES=none </dev/null)" ""
    assert_eq "$NAME: unknown STYLES fails" "$(styles -e STYLES=colorful </dev/null)" "failed"
    assert_eq "$NAME: styles.yaml without a section fails" "$(styles <<<"list: []")" "failed"
    # A server that started before must still start, only without styles.
    assert_eq "$NAME: a pattern as DOMAIN turns the styles off" "$(styles -e HTTP_ONLY=1 -e 'DOMAIN=~^maps\.' </dev/null)" ""
    assert_eq "$NAME: styles with the first domain that is no pattern" "$(styles -e 'DOMAIN=*.example.com,example.org' </dev/null)" \
        "--styles-base-url https://example.org"
    mkdir -p "$DATA_DIR/own/styles"
    touch "$DATA_DIR/own/styles/colorful.de.json"
    docker run --rm -e DOMAIN=example.com -v "$frontend_dir:/data/frontend:ro" -v "$DATA_DIR/own:/data/static:ro" \
        --entrypoint /scripts/styles.sh "$NAME:latest" --static /data/static --static "/data/$bundle" \
        </dev/null >/dev/null 2>"$DATA_DIR/styles.log"
    assert_contains "$NAME: warning about own files in styles/" "$(cat "$DATA_DIR/styles.log")" "/data/static/styles/ has JSON files"
    mkdir -p "$DATA_DIR/old/assets/glyphs/noto_sans_regular" "$DATA_DIR/old/assets/sprites/basics"
    touch "$DATA_DIR/old/assets/glyphs/noto_sans_regular/0-255.pbf" "$DATA_DIR/old/assets/sprites/basics/sprites.json"
    COPYFILE_DISABLE=1 tar -cf "$DATA_DIR/old/frontend-tiny.br.tar" -C "$DATA_DIR/old" assets
    assert_eq "$NAME: no styles with an old frontend" \
        "$(frontend_dir="$DATA_DIR/old" styles </dev/null)" ""
    output=$(docker run --rm -e DOMAIN=example.com -e FRONTEND=none --entrypoint /scripts/styles.sh \
        "$NAME:latest" --static /data -c /etc/versatiles/tiles.yaml 2>"$DATA_DIR/styles.log") || output="failed"
    assert_eq "$NAME: no styles without fonts and icons" "$output" ""
    assert_contains "$NAME: no styles without fonts and icons, message" "$(cat "$DATA_DIR/styles.log")" "No styles, because"

    # The default styles, as behind a proxy with TLS that serves /maps.
    echo "  🧪 Styles through nginx: $NAME:latest"
    dir="$DATA_DIR/styles"
    mkdir -p "$dir/tiles"
    cp -R "$frontend_dir" "$dir/frontend"
    cp ./testdata/chioggia.versatiles "$dir/tiles/osm-vector.versatiles"
    start_http_container "$NAME:latest" -v "$dir:/data" -p 127.0.0.1:0:80 \
        -e DOMAIN=example.com -e HTTP_ONLY=1 -e PUBLIC_URL=https://example.org/maps \
        -e FRONTEND=tiny -e TILE_SOURCES=osm-vector.versatiles
    wait_for_http "http://127.0.0.1:${HOST_PORT}/tiles/index.json" 60
    port80=$(docker port "$CONTAINER_ID" 80 | head -n1 | sed 's/.*://')
    assert_style_urls "$NAME" "http://127.0.0.1:${port80}" https://example.org/maps colorful.local 14/8750/5880
    stop_container

    # HTTPS with several domains (#63). A self-signed certificate for both
    # stands where certbot keeps it, in the folder of the first domain, so ACME
    # is skipped and Let's Encrypt is never contacted.
    echo "  🧪 HTTPS with several domains: $NAME:latest"
    dir="$DATA_DIR/https"
    mkdir -p "$dir/certificates/live/example.com" "$dir/tiles"
    cp ./testdata/chioggia.versatiles "$dir/tiles/"
    docker run --rm --entrypoint openssl -v "$dir/certificates/live/example.com:/out" "$NAME:latest" \
        req -x509 -newkey rsa:2048 -nodes -days 90 -subj /CN=example.com \
        -addext "subjectAltName=DNS:example.com,DNS:www.example.com" \
        -keyout /out/privkey.pem -out /out/fullchain.pem 2>/dev/null
    start_http_container "$NAME:latest" -v "$dir:/data" -p 127.0.0.1:0:80 -p 127.0.0.1:0:443 \
        -e "DOMAIN=example.com, www.example.com" -e EMAIL=test@example.com -e FRONTEND=none \
        -e TILE_SOURCES=chioggia.versatiles
    wait_for_http "http://127.0.0.1:${HOST_PORT}/tiles/index.json" 60
    assert_contains "$NAME: certificate of the first domain found" "$(docker logs "$CONTAINER_ID" 2>&1)" \
        "Existing cert valid for more than 30 days - skipping ACME."
    assert_contains "$NAME: server_name lists the domains" "$(docker exec "$CONTAINER_ID" cat /etc/nginx/nginx.conf)" \
        "server_name example.com www.example.com;"
    port80=$(docker port "$CONTAINER_ID" 80 | head -n1 | sed 's/.*://')
    port443=$(docker port "$CONTAINER_ID" 443 | head -n1 | sed 's/.*://')
    output=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -H "Host: www.example.com" \
        "http://127.0.0.1:${port80}/tiles/index.json" || true)
    assert_eq "$NAME: HTTP redirects to HTTPS" "$output" "301 https://www.example.com/tiles/index.json"
    output=$(curl -sk --resolve "www.example.com:${port443}:127.0.0.1" \
        "https://www.example.com:${port443}/tiles/index.json" || true)
    assert_eq "$NAME: tiles over HTTPS" "$output" '["chioggia"]'
    stop_container

    # Owners in /data. A volume rather than a folder of the host, as Docker
    # Desktop doesn't enforce owners there. Everything starts out owned by vs,
    # and must end up with vs owning only what it serves from.
    echo "  🧪 Owners in /data: $NAME:latest"
    volume=$(docker volume create)
    # An own list of styles too, in a file that only root can read.
    styles_yaml="styles:
  list:
    - name: map
      builder: osm
      options: { theme: gray, urls: { osm: /tiles/chioggia/tiles.json } }"
    docker run --rm --entrypoint sh -v "$dir:/from:ro" -v "$volume:/data" -e "STYLES_YAML=$styles_yaml" "$NAME:latest" -c '
        cp -R /from/certificates /from/tiles /data/
        ln -s /data/certificates/live/example.com/privkey.pem /data/tiles/link
        chown -R vs:vs /data
        printf "%s\n" "$STYLES_YAML" >/data/styles.yaml
        chown root:root /data/styles.yaml && chmod 600 /data/styles.yaml
        chmod 777 /data'
    start_http_container "$NAME:latest" -v "$volume:/data" \
        -e DOMAIN=example.com,www.example.com -e EMAIL=test@example.com -e FRONTEND=tiny \
        -e TILE_SOURCES=chioggia.versatiles
    wait_for_http "http://127.0.0.1:${HOST_PORT}/tiles/index.json" 90
    owners=$(docker exec "$CONTAINER_ID" sh -c 'cd /data && stat -c "%n:%U" . certificates \
        certificates/live/example.com/privkey.pem frontend frontend/frontend-tiny.br.tar log static tiles' | tr '\n' ' ')
    assert_eq "$NAME: owners" "$owners" ".:root certificates:root certificates/live/example.com/privkey.pem:root frontend:vs frontend/frontend-tiny.br.tar:vs log:root static:vs tiles:vs "
    as_vs() { # as_vs <command>: "yes" if vs may run it, otherwise "no"
        docker exec -u vs "$CONTAINER_ID" sh -c "$1" >/dev/null 2>&1 && echo yes || echo no
    }
    assert_eq "$NAME: vs can write to tiles" "$(as_vs 'touch /data/tiles/test')" "yes"
    assert_eq "$NAME: vs can't write to certificates" "$(as_vs 'touch /data/certificates/test')" "no"
    assert_eq "$NAME: vs can't replace certificates" "$(as_vs 'mv /data/certificates /data/test')" "no"
    assert_eq "$NAME: vs can't read the private key" \
        "$(as_vs 'cat /data/certificates/live/example.com/privkey.pem')" "no"
    assert_eq "$NAME: vs can't write to log" "$(as_vs 'touch /data/log/test')" "no"
    server_user=$(docker exec "$CONTAINER_ID" sh -c 'stat -c %U "/proc/$(pgrep -f "^versatiles serve" | head -n1)"')
    assert_eq "$NAME: versatiles runs as vs" "$server_user" "vs"
    assert_style_urls "$NAME, own styles.yaml" "http://127.0.0.1:${HOST_PORT}" https://example.com map 14/8750/5880
    code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${HOST_PORT}/styles/colorful.de.json" || true)
    assert_eq "$NAME, own styles.yaml: replaces the default styles" "$code" "404"
    docker stop --time=3 "$CONTAINER_ID" >/dev/null
    docker volume rm "$volume" >/dev/null 2>&1 || true

    # Certificates from an ACME server: Pebble, Let's Encrypt's own test server.
    # Both containers share one network, where example.com is 127.0.0.1, and
    # Pebble checks each challenge through nginx on port 80. Certbot gets
    # Pebble's address, and is told to renew every time, from its global config
    # file, so the scripts run as they are.
    echo "  🧪 Certificate issued and renewed: $NAME:latest"
    dir="$DATA_DIR/acme"
    mkdir -p "$dir/data/tiles"
    cp ./testdata/chioggia.versatiles "$dir/data/tiles/"
    cat >"$dir/pebble.json" <<EOF
{ "pebble": {
    "listenAddress": "0.0.0.0:14000", "managementListenAddress": "0.0.0.0:15000",
    "certificate": "test/certs/localhost/cert.pem", "privateKey": "test/certs/localhost/key.pem",
    "httpPort": 80, "tlsPort": 443, "retryAfter": { "authz": 1, "order": 1 },
    "profiles": { "default": { "description": "90 days", "validityPeriod": 7776000 } }
} }
EOF
    cat >"$dir/cli.ini" <<EOF
server = https://localhost:14000/dir
no-verify-ssl = true
force-renewal = true
no-random-sleep-on-renew = true
EOF
    # AUTHZREUSE=0: every renewal has to pass a new challenge.
    pebble=$(docker run -d --rm --add-host example.com:127.0.0.1 -p 127.0.0.1:0:8080 \
        -e PEBBLE_VA_NOSLEEP=1 -e PEBBLE_WFE_NONCEREJECT=0 -e PEBBLE_AUTHZREUSE=0 \
        -v "$dir/pebble.json:/pebble.json:ro" ghcr.io/letsencrypt/pebble:2.10.3 -config /pebble.json)
    HOST_PORT=$(docker port "$pebble" 8080 | head -n1 | sed 's/.*://')
    start_acme() { # start_acme <renewal interval in seconds>
        CONTAINER_ID=$(docker run -d --rm --network "container:$pebble" \
            -v "$dir/data:/data" -v "$dir/cli.ini:/etc/letsencrypt/cli.ini:ro" \
            -e DOMAIN=example.com -e EMAIL=test@example.com -e FRONTEND=none \
            -e TILE_SOURCES=chioggia.versatiles -e "CERT_RENEW_INTERVAL=$1" "$NAME:latest")
        wait_for_http "http://127.0.0.1:${HOST_PORT}/tiles/index.json" 60
    }
    served_cert() { # served_cert <openssl x509 option>: from the certificate nginx sends
        docker exec "$CONTAINER_ID" sh -c "openssl s_client -connect 127.0.0.1:443 \
            -servername example.com </dev/null 2>/dev/null | openssl x509 -noout $1" || true
    }
    start_acme 86400
    assert_contains "$NAME: certificate issued by Pebble" "$(served_cert -issuer)" "Pebble"
    issued=$(served_cert -serial)
    docker stop --time=3 "$CONTAINER_ID" >/dev/null

    # A new container with the same data, as after an update of the image: it
    # sets the owners again, keeps the certificate, and renews it.
    start_acme 5
    assert_contains "$NAME: certificate kept by a new container" "$(docker logs "$CONTAINER_ID" 2>&1)" \
        "Existing cert valid for more than 30 days - skipping ACME."
    renewed=$issued
    deadline=$((SECONDS + 60))
    while [[ -z "$renewed" || "$renewed" == "$issued" ]] && ((SECONDS < deadline)); do
        sleep 1
        renewed=$(served_cert -serial)
    done
    if [[ -z "$issued" || -z "$renewed" || "$renewed" == "$issued" ]]; then
        docker logs "$CONTAINER_ID" >&2 || true
        docker exec "$CONTAINER_ID" tail -n 40 /data/certificates/logs/letsencrypt.log >&2 || true
        _fail "$NAME: nginx serves the renewed certificate" "issued: '$issued'" "served: '$renewed'"
    fi
    _pass "$NAME: nginx serves the renewed certificate"
    docker stop --time=3 "$CONTAINER_ID" "$pebble" >/dev/null

    echo "  🧪 Tile names: $NAME:latest"
    mkdir -p "$DATA_DIR/tiles"
    cp ./testdata/chioggia.versatiles "$DATA_DIR/tiles/chioggia.20261123.versatiles"
    cp ./testdata/chioggia.versatiles "$DATA_DIR/tiles/osm.versatiles"
    mkdir -p "$DATA_DIR/static"
    echo "hello" >"$DATA_DIR/static/hello.txt"
    # A stand-in for the tiny frontend, with a library in a versioned folder
    # and the same one unversioned. Its tag file names the pinned
    # FRONTEND_VERSION, so it is served instead of being downloaded. A plain
    # tar works under the .br.tar name, as each entry's compression is read
    # from its own extension.
    mkdir -p "$DATA_DIR/fake/assets/lib/lib@1.0.0" "$DATA_DIR/fake/assets/lib/lib" "$DATA_DIR/frontend"
    echo "versioned" >"$DATA_DIR/fake/assets/lib/lib@1.0.0/lib.js"
    echo "unversioned" >"$DATA_DIR/fake/assets/lib/lib/lib.js"
    COPYFILE_DISABLE=1 tar -cf "$DATA_DIR/fake.tar" -C "$DATA_DIR/fake" assets
    cp "$DATA_DIR/fake.tar" "$DATA_DIR/frontend/frontend-tiny.br.tar"
    echo "v0.0.0-test" >"$DATA_DIR/frontend/frontend-tiny.br.tar.version"
    # --memory: the cache is sized from the container's memory limit (#65).
    start_http_container "$NAME:latest" -v "$DATA_DIR:/data" -p 127.0.0.1:0:80 --memory 512m \
        -e DOMAIN=localhost -e HTTP_ONLY=1 -e FRONTEND=tiny -e FRONTEND_VERSION=v0.0.0-test \
        -e TILE_SOURCES=chioggia.20261123.versatiles,osm.versatiles
    wait_for_http "http://127.0.0.1:${HOST_PORT}/tiles/index.json" 60
    index=$(curl -sf "http://127.0.0.1:${HOST_PORT}/tiles/index.json" || true)
    assert_eq "$NAME: tile names" "$index" '["chioggia","osm-vector"]'
    for id in chioggia chioggia.20261123 osm-vector osm; do
        code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${HOST_PORT}/tiles/$id/14/8750/5880" || true)
        assert_eq "$NAME: tile at /tiles/$id/" "$code" "200"
    done

    # Caching through nginx (port 80): nginx keeps tiles as long as versatiles
    # allows, never static files, and only a 404 among the errors. Browsers get
    # the header of versatiles, and one for errors.
    echo "  🧪 Caching through nginx: $NAME:latest"
    NGINX_PORT=$(docker port "$CONTAINER_ID" 80 | head -n1 | sed 's/.*://')
    wait_for_http "http://127.0.0.1:${NGINX_PORT}/tiles/index.json" 60
    header() { # header <name> <path>: the value of a response header, via nginx
        curl -s -o /dev/null -D - "http://127.0.0.1:${NGINX_PORT}$2" |
            tr -d '\r' | awk -v name="$1" 'tolower($0) ~ "^" tolower(name) ": " { sub(/^[^:]*: /, ""); print }'
    }
    tile=/tiles/osm-vector/14/8750/5880
    assert_eq "$NAME: tile Cache-Control" "$(header Cache-Control $tile)" "public, max-age=2419200, no-transform"
    assert_eq "$NAME: tile cached in nginx" "$(header X-Cache $tile)" "HIT"
    assert_eq "$NAME: tile Cache-Control on a cache hit" "$(header Cache-Control $tile)" "public, max-age=2419200, no-transform"
    assert_eq "$NAME: static Cache-Control" "$(header Cache-Control /hello.txt)" "no-cache"
    header X-Cache /hello.txt >/dev/null
    assert_eq "$NAME: static not cached in nginx" "$(header X-Cache /hello.txt)" "MISS"
    assert_eq "$NAME: 404 Cache-Control" "$(header Cache-Control /missing.txt)" "public, max-age=300"
    assert_eq "$NAME: 404 cached in nginx" "$(header X-Cache /missing.txt)" "HIT"

    # Versioned libraries get a year once the image's versatiles has
    # --immutable, and "no-cache" before; unversioned ones always "no-cache".
    serve_help=$(docker run --rm --entrypoint versatiles "$NAME:latest" serve --help 2>&1 || true)
    if [[ "$serve_help" == *"--immutable"* ]]; then
        versioned="public, max-age=31536000, immutable"
    else
        versioned="no-cache"
    fi
    assert_eq "$NAME: versioned library Cache-Control" "$(header Cache-Control /assets/lib/lib@1.0.0/lib.js)" "$versioned"
    assert_eq "$NAME: unversioned library Cache-Control" "$(header Cache-Control /assets/lib/lib/lib.js)" "no-cache"

    # The cache is on disk and sized from the 512 MiB memory limit, not from
    # the host's RAM (#65): 60 % for max_size, 1 % of that for keys_zone.
    assert_contains "$NAME: cache sizes" "$(docker logs "$CONTAINER_ID" 2>&1)" "Cache keys=3145k, max=314572k"
    cached=$(docker exec "$CONTAINER_ID" find /var/cache/nginx/tiles -type f | wc -l | tr -d ' ')
    if ((cached == 0)); then
        _fail "$NAME: cache on disk" "no files in /var/cache/nginx/tiles"
    fi
    _pass "$NAME: cache on disk ($cached files)"
    stop_container
    # The container owns the files now; on Linux the runner may not delete them.
    rm -rf "$DATA_DIR" 2>/dev/null || true

    print_test_summary
fi

###############################################################################
# 3. Optional multi‑arch push
###############################################################################
if $needs_push; then
    echo "🚀 Building and pushing images to Docker Hub"
    build_push_image versatiles-nginx "$NAME" "latest,$VER" "./versatiles-nginx/Dockerfile"
    update_docker_description versatiles-nginx
fi
