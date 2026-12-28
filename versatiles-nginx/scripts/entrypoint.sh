#!/usr/bin/env bash
#
# entrypoint.sh — Main entrypoint for versatiles-nginx container
#
# DESCRIPTION
#   Orchestrates the startup sequence for the VersaTiles nginx container.
#   Sets up the data directory, downloads required frontend and tile data,
#   configures and starts nginx as a reverse proxy, then launches the
#   VersaTiles backend server.
#
# REQUIRED ENVIRONMENT VARIABLES
#   DOMAIN          Domain name(s) for nginx configuration, comma-separated
#   FRONTEND        Frontend variant (standard|dev|min|tiny|none)
#   TILE_SOURCES    Comma-separated list of tile files to download
#   EMAIL           Email for SSL certificate registration (if not HTTP_ONLY)
#
# OPTIONAL ENVIRONMENT VARIABLES
#   HTTP_ONLY           Skip SSL certificates, run HTTP-only mode
#   FRONTEND_VERSION    Frontend release tag, e.g. v3.20.0 (default: latest)
#   BBOX                Bounding box for tile cropping (lng_min,lat_min,lng_max,lat_max)
#   CACHE_SIZE_KEYS     Nginx cache keys zone size (default: 1% of the max size)
#   CACHE_SIZE_MAX      Nginx cache max size (default: 60% of the memory limit,
#                       at most half the free disk space)
#   STYLES              "none" turns the map styles off (default: on)
#   PUBLIC_URL          Public URL in the styles (default: https://<first domain>)
#   CERT_MIN_DAYS       Min certificate validity before renewal (default: 30)
#   CERT_RENEW_INTERVAL Renewal check interval in seconds (default: 86400)
#
# BEHAVIOR
#   1. Create the folders in /data and set their owners: vs for frontend,
#      static and tiles; root for /data itself, certificates and log
#   2. Fetch frontend variant (calls fetch_frontend.sh as vs:vs)
#   3. Fetch tile data sources (calls fetch_data.sh as vs:vs)
#   4. Set up the map styles (calls styles.sh as vs:vs)
#   5. Configure and start nginx reverse proxy (calls nginx_start.sh)
#   6. Launch VersaTiles backend server on port 8080
#
# ARCHITECTURE
#   - Nginx (port 80/443): Reverse proxy with a cache on disk
#   - VersaTiles (port 8080): Backend tile server (runs as vs:vs user)
#   - Certbot: Automatic SSL certificate management (if HTTPS mode)
#
# EXIT CODES
#   Inherits from VersaTiles backend (this script execs into it)
#
set -euo pipefail

. /scripts/utils.sh

# Owners in the volume. Root runs nginx and certbot, so /data itself and what
# those two use belong to root; vs gets only the folders it serves from. A
# failure is only a warning, as folders may be mounted read-only.
# -h: change a symlink itself, never the file it points to.
own() { # own <user:group> <path>
    chown -hR "$1" "$2" || log "Can't make $1 the owner of everything in $2" WARN
}
mkdir -p /data
chown root:root /data || log "Can't make root the owner of /data" WARN
chmod 755 /data || log "Can't set the permissions of /data" WARN
mkdir -p /data/frontend /data/log /data/static /data/tiles
if [ -d /data/certificates ]; then
    own root:root /data/certificates
    chmod 700 /data/certificates || log "Can't set the permissions of /data/certificates" WARN
fi
own root:root /data/log
own vs:vs /data/frontend
own vs:vs /data/static
own vs:vs /data/tiles

versatiles_args=(--static /data/static)
# shellcheck disable=SC2207
versatiles_args+=($(su-exec vs:vs /scripts/fetch_frontend.sh))
# shellcheck disable=SC2207
versatiles_args+=($(su-exec vs:vs /scripts/fetch_data.sh))

# Root opens the user's styles.yaml, as vs may not be allowed to read it.
styles_file=/dev/null
if [ -f /data/styles.yaml ]; then
    styles_file=/data/styles.yaml
elif [ -e /data/styles.yaml ]; then
    log "/data/styles.yaml isn't a file, so it is ignored" WARN
fi
# shellcheck disable=SC2207
versatiles_args+=($(su-exec vs:vs /scripts/styles.sh "${versatiles_args[@]}" <"$styles_file"))

# The frontend also has each library in a folder named with its version
# (assets/lib/<name>@<version>/), whose files never change under that path, so
# browsers may keep them for a year. Only a versatiles with `--immutable` can
# say so; an older one sends them with "no-cache", like every other static
# file. Looked up in the help rather than by version number, and captured
# first: `grep -q` in a pipe would end it early and fail it under pipefail.
serve_help=$(versatiles serve --help 2>&1 || true)
if [[ "$serve_help" == *"--immutable"* ]]; then
    versatiles_args+=(--immutable 'assets/lib/*@*/**')
else
    log "This versatiles has no --immutable: versioned libraries are sent with no-cache" WARN
fi

/scripts/nginx_start.sh

############### start VersaTiles ############
log "Launching VersaTiles backend with arguments: ${versatiles_args[*]}"
exec su-exec vs:vs versatiles serve -p 8080 "${versatiles_args[@]}"
