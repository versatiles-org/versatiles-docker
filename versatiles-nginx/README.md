# Docker Image: versatiles‑nginx

A production‑ready, **zero‑dependency** image that bundles

* a [VersaTiles](https://github.com/versatiles-org/versatiles-rs) tile server (`versatiles serve`)
* an **Nginx** reverse‑proxy & tile cache
* an optional static [front‑end](https://github.com/versatiles-org/versatiles-frontend)
* ready‑to‑use **map styles** for websites and native apps
* automatic HTTPS certificates via **Let’s Encrypt**

in **one single container**.

## Quick Start

Point a domain (e.g. `maps.example.com`) at your server, then run:

```bash
docker run -d --name versatiles \
  -p 80:80 -p 443:443 \
  -v "$(pwd)/data:/data" \
  -e DOMAIN=maps.example.com \
  -e EMAIL=admin@example.com \
  -e FRONTEND=standard \
  -e TILE_SOURCES=osm-vector.versatiles \
  -e BBOX="9.5,46.3,17.2,49.1" \
  versatiles/versatiles-nginx:latest
```

> [!IMPORTANT]
> `DOMAIN` must resolve to this server and port 80 must be reachable from the
> internet: the first start obtains a Let’s Encrypt certificate via ACME
> HTTP‑01. Renewal checks then run in the background. If ACME fails, the
> container waits 15 minutes before it exits, so that a restart policy can't
> run into Let’s Encrypt’s rate limits. Certbot’s log is in
> `/data/certificates/logs/`.

The first start also downloads the frontend and the map data. The optional `BBOX` crops the
download to one region — worth setting, since the full `osm-vector.versatiles` planet
is ~66 GB and nothing is served until it has finished downloading.

Then open `https://maps.example.com/` for the map, or give an app the URL of a
[map style](#map-styles), such as `https://maps.example.com/styles/colorful.local.json`.

To run **without TLS** — behind a CDN, a load balancer, or on a private network
— set `HTTP_ONLY=1` and omit `EMAIL` and `-p 443:443`.

## Environment Variables

| Variable              | Required           | Default          | Purpose                                                                     |
|-----------------------|--------------------|------------------|-----------------------------------------------------------------------------|
| `DOMAIN`              | **Yes**            | –                | Domain served by Nginx and used for ACME issuance. Several are separated by commas, e.g. `example.com,www.example.com`; the certificate covers all of them. |
| `EMAIL`               | Unless `HTTP_ONLY` | –                | Contact address for ACME registration.                                      |
| `FRONTEND`            | **Yes**            | –                | UI bundle: `standard`, `dev`, `min`, `tiny`, `blank`, or `none`.            |
| `FRONTEND_VERSION`    | No                 | `latest`         | Frontend release, e.g. `v3.20.0` — see [Frontend](#frontend).               |
| `TILE_SOURCES`        | **Yes**            | –                | Comma‑separated tile archives — see [Tile Data](#tile-data).                |
| `STYLES`              | No                 | on               | `none` turns the [map styles](#map-styles) off.                             |
| `PUBLIC_URL`          | No                 | `https://` and the first `DOMAIN` | URL under which others reach the server, used in the [map styles](#map-styles). |
| `BBOX`                | No                 | –                | `lng_min,lat_min,lng_max,lat_max`. Crops **downloads** only.                |
| `HTTP_ONLY`           | No                 | –                | Serve plain HTTP on port 80, no certificates. For use behind a proxy.       |
| `CACHE_SIZE_KEYS`     | No                 | 1 % of max       | Nginx `keys_zone` size, e.g. `16m`. See [Caching](#caching).                |
| `CACHE_SIZE_MAX`      | No                 | 60 % of memory   | Maximum cached bytes, e.g. `2g`. See [Caching](#caching).                   |
| `CERT_MIN_DAYS`       | No                 | `30`             | Skip ACME on startup if the current certificate is valid for longer.        |
| `CERT_RENEW_INTERVAL` | No                 | `86400` (24 h)   | Seconds between background `certbot renew` attempts.                        |

## Data Directory

The container needs **one** bind‑mount at `/data`:

```
/data
 ├─ certificates/   Let’s Encrypt config & live certificates
 ├─ frontend/       downloaded UI bundle and its release tag (unless FRONTEND=none)
 ├─ log/            Nginx access & error logs
 ├─ static/         your static files (served before frontend files)
 ├─ styles.yaml     your choice of map styles (optional)
 └─ tiles/          tile archives
```

VersaTiles and the downloads run as the unprivileged user `vs`, with uid and gid
`10001`. At every start the container makes `frontend/`, `static/` and `tiles/`
with everything in them owned by `vs`, and `/data` itself, `certificates/` and
`log/` owned by root. Symlinks aren't followed, so `vs` must be able to read the
file a link points to. The ids
are fixed when the image is built; setting `UID` or `GID` when running it
changes nothing.

## Frontend

The frontend is downloaded from the [frontend releases](https://github.com/versatiles-org/versatiles-frontend/releases) into `/data/frontend/<variant>.br.tar`, and the release tag it came from into `<variant>.br.tar.version`. At every start the container looks up the latest release and downloads it if the tag differs, so a restart brings the frontend up to date. To keep one release, set `FRONTEND_VERSION`, e.g. `v3.20.0`. If GitHub can't be reached, the container keeps the frontend it has and logs a warning.

## Tile Data

Each entry in `TILE_SOURCES` is resolved against `/data/tiles/`:

| State          | Behaviour                                                                                          |
|----------------|----------------------------------------------------------------------------------------------------|
| File present   | Served as‑is. Nothing is downloaded, modified, or deleted.                                          |
| File missing   | Downloaded once from [download.versatiles.org](https://download.versatiles.org/), then kept.        |

Tiles are served at `/tiles/{name}/{z}/{x}/{y}`, where `{name}` is the part of
the filename before its first dot — `osm-vector.versatiles` and a dated
`osm-vector.20261101.versatiles` both become `/tiles/osm-vector/…`, which is
where the frontends load the map from. A file whose name has more than that is
also served under its name without the extension, e.g.
`/tiles/osm-vector.20261101/…`.

> [!NOTE]
> The hosted tilesets were renamed so each name ends with its format:
> `osm` → `osm-vector`, `landcover-vectors` → `landcover-vector`,
> `hillshade-vectors` → `hillshade-vector`, `bathymetry-vectors` →
> `bathymetry-vector`, `elevation` → `elevation-raster`, `satellite` →
> `satellite-raster`. Old names in `TILE_SOURCES` still work: the file is
> downloaded under its new name but saved under the old one, and served under
> both (`/tiles/osm-vector/…` and `/tiles/osm/…`). To switch to the new name
> without downloading again, rename the file in `data/tiles/` along with the
> entry in `TILE_SOURCES`.

### Serving your own tile data

To serve data you built yourself — e.g. with
[versatiles-planetiler](https://github.com/versatiles-org/versatiles-docker/tree/main/versatiles-planetiler)
— put the `.versatiles`, `.mbtiles` or `.pmtiles` file into the volume and name
it in `TILE_SOURCES`:

```bash
cp my-region.mbtiles data/tiles/
docker run … -e TILE_SOURCES=my-region.mbtiles …
```

Mixed lists work: `TILE_SOURCES=osm-vector.versatiles,my-region.mbtiles` downloads the
first and serves the second from disk.

The frontends show the tiles served as `osm-vector`. A versatiles-planetiler
result such as `osm-vector.20261101.versatiles` is served under that name; give
other OSM tiles a name starting with `osm-vector.` to show them in the frontends.

> [!IMPORTANT]
> A name with no matching file is treated as a download request — so a typo in a
> local filename makes startup fail with `Download failed for …`. Check it
> against `ls data/tiles/`.
>
> `BBOX` applies only to downloads. Files you supply are served exactly as they
> are, whatever area they cover.

## Map Styles

The server builds [MapLibre styles](https://maplibre.org/maplibre-style-spec/) when they are requested, in every theme of [@versatiles/style](https://github.com/versatiles-org/versatiles-style) and every language of the tiles. All URLs in them are absolute, so native apps can use them too.

| URL                                 | Content                                         | Needs the tiles                  |
|-------------------------------------|-------------------------------------------------|----------------------------------|
| `/styles/index.json`                | all styles, with their themes and languages     | –                                |
| `/styles/{theme}.{language}.json`   | a map style, such as `/styles/colorful.de.json` | `osm-vector`                     |
| `/styles/satellite.{language}.json` | satellite images with labels                    | `satellite-raster`, `osm-vector` |

`local` is the language for local names, as in `/styles/colorful.local.json`.

The fonts and icons come from the frontend, so with `FRONTEND=none` there are no styles; `FRONTEND=blank` has only the fonts and icons. A style wins over a file with the same name in `/data/static/styles/`. `STYLES=none` turns the styles off.

### Behind a proxy

The URLs in the styles start with `https://` and the first name in `DOMAIN`, or with `http://` if `HTTP_ONLY` is set. If others reach your server under another URL, set `PUBLIC_URL`, for example when a proxy or CDN handles TLS:

```bash
docker run … -e HTTP_ONLY=1 -e DOMAIN=maps.example.com -e PUBLIC_URL=https://maps.example.com …
```

It may contain a path, such as `https://example.com/maps`; your proxy must then remove `/maps` before it passes a request on.

### Choosing the styles

To choose the styles or change their options, put a file `styles.yaml` into the volume. It replaces the styles above, and contains the section `styles` of a [versatiles config file](https://github.com/versatiles-org/versatiles-rs/blob/main/versatiles/CONFIG.md#styles), without `base_url`:

```yaml
# data/styles.yaml
styles:
  list:
    - name: "{theme}.{language}"
      builder: osm
      themes: [colorful, gray-dark]
      languages: [local, en, de]
```

Restart the container after a change.

### Upgrading from an image without styles

Older images had no styles. Your `docker run` command, your data and the URLs of tiles and frontend stay the same, and the styles are on after the update. Check these cases:

| If you …                                                  | then …                                                                                   |
|-----------------------------------------------------------|------------------------------------------------------------------------------------------|
| have JSON files in `data/static/styles/`                  | a style with the same name is served instead, also `index.json`. Rename your files, or set `STYLES=none`. |
| use `HTTP_ONLY` behind a proxy or CDN with TLS            | set `PUBLIC_URL`, or the styles contain `http://` URLs, which don't load on `https://` pages. |
| publish another port than 443, such as `-p 8443:443`      | set `PUBLIC_URL` with that port.                                                         |
| pin an old `FRONTEND_VERSION`, or use `FRONTEND=none`     | there are no styles, because their icons or fonts are missing. The log says so.          |
| serve tiles as `osm-vector` that don't follow the [Shortbread schema](https://shortbread-tiles.org/schema/) | the styles show an incomplete map. Set `STYLES=none`. |
| don't want the styles                                     | set `STYLES=none`. Everything under `/styles/` is then as before.                         |

## Admin Commands

```bash
# Container health
docker inspect --format='{{json .State.Health}}' versatiles

# Clear the tile cache
docker exec versatiles /scripts/nginx_clear.sh

# Realtime Nginx stats (stub_status)
docker exec versatiles curl -s http://127.0.0.1:8090/_nginx_status

# Startup & runtime logs (Nginx logs are in /data/log)
docker logs -f versatiles
```

## How It Works

1. `entrypoint.sh`
   * downloads the chosen **front‑end** release,
   * downloads any **tile archives** not already present in `/data/tiles/`,
   * sets up the **map styles**,
   * ensures a valid **TLS certificate** (launching a minimal Nginx for the ACME challenge if needed),
   * generates an optimised **Nginx** configuration (cache sizes based on the memory limit and the free disk space).
2. Nginx starts (or reloads) and a background loop renews the certificate.
3. `versatiles serve` — running as the unprivileged `vs` user — answers all requests proxied by Nginx.

## Caching

Nginx keeps a response as long as the `Cache-Control` header of `versatiles serve` allows: tiles for four weeks, static files not at all, so changes in `/data/static/` show at once. A `404` is kept for one minute, other errors never. Browsers get the header of `versatiles serve`; a `404` gets five minutes, other errors `no-store`. The frontend's libraries in folders named with their version (`assets/lib/<name>@<version>/`) are sent with `immutable` and may be kept for a year. The same holds for such folders in `/data/static/`. The [Caching page](https://docs.versatiles.org/basics/caching) explains the reasons.

Nginx keeps its cache on the container's disk, in `/var/cache/nginx/tiles`, and empties it at every start. Tiles requested often are still served from RAM, from the kernel's page cache. By default the cache may grow to 60 % of the container's memory limit (`--memory`, or the host's RAM without one), but to at most half the free disk space. Its keys get 1 % of that, at least 1 MB, which holds about 8,000 keys.
