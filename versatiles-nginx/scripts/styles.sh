#!/usr/bin/env bash
#
# styles.sh — Set up the map styles that VersaTiles builds on request
#
# DESCRIPTION
#   Turns on the styles at /styles/, with absolute URLs, unless they are
#   disabled or the static files contain no fonts and icons.
#
# USAGE
#   styles.sh <arguments of versatiles serve…> </data/styles.yaml
#
#   The files and folders among the arguments are searched for fonts and icons.
#   Stdin is the user's styles.yaml, or empty. It is read from stdin because
#   root can read it in any case, but this script runs as vs.
#
# REQUIRED ENVIRONMENT VARIABLES
#   DOMAIN      Domain name(s), comma-separated. The first is used in the styles
#
# OPTIONAL ENVIRONMENT VARIABLES
#   STYLES      "none" turns the styles off (default: on)
#   PUBLIC_URL  URL under which others reach this server
#               (default: https:// and the first domain, http:// if HTTP_ONLY)
#   HTTP_ONLY   See nginx_start.sh
#
# BEHAVIOR
#   1. Exit early if the styles are disabled, or if there are no fonts and
#      icons for them (not checked with a styles.yaml)
#   2. Find the public URL; exit early if DOMAIN has only patterns
#   3. Append styles.yaml to the versatiles config, which fetch_data.sh wrote
#
# OUTPUT
#   Prints "--styles-base-url <URL>" to stdout for use by entrypoint
#   Returns empty output if the styles are off
#
# EXIT CODES
#   0    Styles set up, or off
#   1    Invalid STYLES, PUBLIC_URL or styles.yaml
#
set -euo pipefail
. /scripts/utils.sh

CONFIG=/etc/versatiles/tiles.yaml

case "${STYLES:-}" in
"" | "default" | "1" | "true" | "yes" | "on") ;;
"none" | "no" | "0" | "false" | "off" | "disabled")
    log "Styles disabled."
    exit 0
    ;;
*)
    log "Unknown STYLES \"${STYLES}\". Allowed: none, or empty for all styles. To choose them, use /data/styles.yaml." ERROR
    exit 1
    ;;
esac

own_styles=$(cat)

# has_fonts_and_icons <folder or tar>
# Looks for the same two files as versatiles. Older frontends have the icons
# under other names, which the styles can't use. The files may be compressed.
# awk reads the whole list: ending the pipe early would fail tar under pipefail.
has_fonts_and_icons() {
    if [ -d "$1" ]; then
        compgen -G "$1/assets/glyphs/noto_sans_regular/0-255.pbf*" >/dev/null &&
            compgen -G "$1/assets/sprites/base.json*" >/dev/null
    elif [[ "$1" == *.tar && -f "$1" ]]; then
        tar -tf "$1" | awk '
            /^(\.\/)?assets\/glyphs\/noto_sans_regular\/0-255\.pbf/ { glyphs = 1 }
            /^(\.\/)?assets\/sprites\/base\.json/ { sprites = 1 }
            END { exit !(glyphs && sprites) }'
    else
        return 1
    fi
}

# Own styles may load fonts and icons from elsewhere, so they aren't checked.
if [ -z "$own_styles" ]; then
    found=""
    for arg in "$@"; do
        if has_fonts_and_icons "$arg"; then found=1; fi
    done
    if [ -z "$found" ]; then
        log "No styles, because the frontend (FRONTEND=${FRONTEND:-}, FRONTEND_VERSION=${FRONTEND_VERSION:-latest}) doesn't have the fonts and icons they need."
        exit 0
    fi
elif ! grep -q '^styles:' <<<"$own_styles"; then
    log "/data/styles.yaml has no section 'styles:'. See the README of this image." ERROR
    exit 1
fi

if [ -n "${PUBLIC_URL:-}" ]; then
    url="$PUBLIC_URL"
    if [[ ! "$url" =~ ^https?://[^[:space:]]+$ ]]; then
        log "PUBLIC_URL '$url' has to be a URL, such as https://maps.example.com" ERROR
        exit 1
    fi
else
    require DOMAIN "domain name for this instance"
    parse_domains
    # nginx also accepts patterns, such as "_", "*.example.com" or "~^maps",
    # which can't be part of a URL.
    host=""
    for domain in "${DOMAINS[@]}"; do
        if [[ "$domain" != [_.~]* && "$domain" != *[*^\\\"\$]* ]]; then
            host="$domain"
            break
        fi
    done
    if [ -z "$host" ]; then
        log "No styles, because DOMAIN '$DOMAIN' isn't a name for their URLs. Set PUBLIC_URL to have them." WARN
        exit 0
    fi
    if [ -n "${HTTP_ONLY:-}" ]; then
        url="http://$host"
        log "The URLs in the styles start with $url. If others reach this server under another URL, for example with https, set PUBLIC_URL." WARN
    else
        url="https://$host"
    fi
fi

if [ -n "$own_styles" ]; then
    log "Using the styles in /data/styles.yaml."
    printf '%s\n' "$own_styles" >>"$CONFIG"
fi

for arg in "$@"; do
    if compgen -G "$arg/styles/*.json" >/dev/null; then
        log "$arg/styles/ has JSON files. A style with the same name is served instead of them; STYLES=none turns the styles off." WARN
    fi
done

log "Serving styles, listed in $url/styles/index.json"
printf '%s' "--styles-base-url $url"
