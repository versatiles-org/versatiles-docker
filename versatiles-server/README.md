# Docker Image: versatiles/versatiles-server

A small Docker image that runs a [VersaTiles server](https://github.com/versatiles-org/versatiles-rs) with ready-to-use map styles. Use it behind your own proxy or on a hosting platform, for websites and native apps.

The server builds [MapLibre styles](https://maplibre.org/maplibre-style-spec/) when they are requested, in every theme of [@versatiles/style](https://github.com/versatiles-org/versatiles-style) and every language of the tiles, with the public URL of your server. Of the other images, only [versatiles-nginx](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles-nginx/README.md) can do this, because it needs a JavaScript engine that the normal `versatiles` binary doesn't contain.

**Base image:** Alpine Linux  
**Architectures:** `linux/amd64`, `linux/arm64`

## Quick Start

Put an `osm-vector.versatiles` file into the folder `data`, from [download.versatiles.org](https://download.versatiles.org/#osm-vector) or [versatiles-planetiler](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles-planetiler/README.md). Then run:

```bash
docker run -p 8080:8080 -v "$(pwd)/data:/data:ro" versatiles/versatiles-server \
  --styles-base-url http://localhost:8080 \
  --static https://github.com/versatiles-org/versatiles-frontend/releases/latest/download/frontend.br.tar.gz \
  osm-vector.versatiles
```

Open <http://localhost:8080/> for the map, and <http://localhost:8080/styles/index.json> for the list of styles.

Everything after the image name is passed to `versatiles serve`:

- **`--styles-base-url`** — The URL under which others reach your server, such as `https://maps.example.org`. It turns the styles on, and all URLs in them start with it. It may contain a path, such as `https://example.org/maps`; your proxy must then remove `/maps` before it passes a request on.
- **`--static`** — A file, folder or URL with static files. The styles need the fonts and icons of [versatiles-frontend](https://github.com/versatiles-org/versatiles-frontend/releases). A URL is loaded at every start, so download the file if your server should start without GitHub.
- **`osm-vector.versatiles`** — The tiles: files in `/data`, or URLs of `.versatiles` or `.pmtiles` files. These are read while serving, without downloading the whole file.

For all options, run `docker run --rm versatiles/versatiles-server --help`.

## Styles

| URL                                 | Content                                         | Needs the tiles                  |
|-------------------------------------|-------------------------------------------------|----------------------------------|
| `/styles/index.json`                | all styles, with their themes and languages     | –                                |
| `/styles/{theme}.{language}.json`   | a map style, such as `/styles/colorful.de.json` | `osm-vector`                     |
| `/styles/satellite.{language}.json` | satellite images with labels                    | `satellite-raster`, `osm-vector` |

`local` is the language for local names, as in `/styles/colorful.local.json`.

The styles find the tiles by these names. A file is served under its name without the extension; to serve another file under such a name, put the name in front: `"[osm-vector]my-region.versatiles"`.

To choose the styles or change their options, use a [config file](https://github.com/versatiles-org/versatiles-rs/blob/main/versatiles/CONFIG.md#styles). Paths in it are relative to its folder:

```yaml
# data/config.yaml
styles:
  base_url: https://maps.example.org
  list:
    - name: "{theme}.{language}"
      builder: osm
      themes: [colorful, gray-dark]
      languages: [local, en, de]
static:
  - src: frontend.br.tar.gz
tiles:
  - name: osm-vector
    src: osm-vector.versatiles
```

```bash
docker run -p 8080:8080 -v "$(pwd)/data:/data:ro" versatiles/versatiles-server --config config.yaml
```

## Hosting Platforms

If your platform builds the image from a `Dockerfile` instead of running a command, put a config file like the one above next to it:

```dockerfile
FROM versatiles/versatiles-server
COPY --chmod=0644 config.yaml /data/
CMD ["--config", "config.yaml"]
```

Without a volume, use URLs for `src`, such as `https://storage.example.org/osm-vector.versatiles` for the tiles. The server listens on port 8080; for another one, add `"--port", "9000"` to `CMD`.

## User

The server runs as the unprivileged user `10001` (group `10001`), so this user must be able to read the mounted files. If a file is readable only by its owner, either run `chmod a+r` on it, or run the container as its owner with `--user "$(id -u):$(id -g)"`.

It writes no files, so it also runs with `--read-only`.

## Which Image Should I Use?

- **versatiles-server**, if you have a proxy or a hosting platform in front of it.
- [versatiles-nginx](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles-nginx/README.md), if the container is reached from the internet directly. It builds the same styles, gets TLS certificates, caches tiles and downloads the map data.
- [versatiles-frontend](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles-frontend/README.md), to look at tiles on your own computer.
- [versatiles](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles/README.md), for the command line tool, for example to convert tiles.

## Signal Handling

This image includes [tini](https://github.com/krallin/tini) as the init system, ensuring containers respond correctly to termination signals (e.g., Ctrl-C in interactive mode) and shut down gracefully in under 1 second.

## About

This Docker image is built from the [versatiles-org/versatiles-docker](https://github.com/versatiles-org/versatiles-docker) repository, specifically the [versatiles-server/](https://github.com/versatiles-org/versatiles-docker/tree/main/versatiles-server) subfolder.

## License

Distributed under the MIT License.
