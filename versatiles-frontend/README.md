# Docker Image: versatiles/versatiles-frontend

A production‑ready Docker image that runs a [VersaTiles server](https://github.com/versatiles-org/versatiles-rs) bundled with the [developer front‑end](https://github.com/versatiles-org/versatiles-frontend).

## Quick Start

Pull the image and display its built‑in help:

```sh
docker run -it --rm versatiles/versatiles-frontend --help
```

## Usage

To serve a VersaTiles container together with the web front‑end using the latest image:

1. Navigate to the directory that contains an `osm-vector.versatiles` file, from [download.versatiles.org](https://download.versatiles.org/osm-vector/) or [versatiles-planetiler](https://github.com/versatiles-org/versatiles-docker/blob/main/versatiles-planetiler/README.md).  
2. Start the server with:

```bash
docker run \
  -p 8080:8080 \
  -v "$(pwd)":/data:ro \
  versatiles/versatiles-frontend:alpine \
  osm-vector.versatiles
```

Open <http://localhost:8080/> in your browser.

## Command Breakdown

- **`docker run`** — Launches the container.  
- **`-p 8080:8080`** — Maps port **8080** inside the container to **8080** on the host.  
- **`-v "$(pwd)":/data:ro`** — Binds the current directory to **/data** inside the container (read‑only).  
- **`versatiles/versatiles-frontend:alpine`** — Specifies the Docker image (see [other tags](https://github.com/versatiles-org/versatiles-docker#versatiles-frontend)).

Everything after the image name is passed to `versatiles serve`:

- **`osm-vector.versatiles`** — Serves the mounted `osm-vector.versatiles` file at `/tiles/osm-vector/`.

The front‑end loads the map from `/tiles/osm-vector/`, and a file is served under its name without the extension. So a file with another name, such as a dated `osm-vector.20261101.versatiles`, shows no map until it is renamed to `osm-vector.versatiles`.

## User

The server runs as the unprivileged user `10001` (group `10001`), so this user must be able to read the mounted files. If a file is readable only by its owner, either run `chmod a+r` on it, or run the container as its owner with `--user "$(id -u):$(id -g)"`.

An image built on top of this one needs `USER root` before it installs packages, and `USER 10001:10001` after that.

## Caching

Tiles may be kept by browsers for four weeks. The front‑end's files are sent with `no-cache`, so browsers check for a newer version on every load and an update of the image shows at once. Only the libraries in folders named with their version (`assets/lib/<name>@<version>/`) are sent with `immutable` and may be kept for a year, because a new version gets a new folder. The [Caching page](https://docs.versatiles.org/basics/caching) explains the reasons.

## Image Variants

This image is available in three variants:

> [!NOTE]
> `latest-alpine`, `latest-debian` and `latest-scratch` are **deprecated aliases** for
> `alpine`, `debian` and `scratch`. They still track the current images, but prefer the
> short names (or `latest`, which tracks `alpine`).

| Variant   | Version                                                                            | Size                                                                                        | Signal Handling                                                               |
|-----------|------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `alpine`  | ![](https://img.shields.io/docker/v/versatiles/versatiles-frontend/alpine?label=)  | ![](https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/alpine?label=)  | ✅ Includes [tini](https://github.com/krallin/tini) for proper signal handling |
| `debian`  | ![](https://img.shields.io/docker/v/versatiles/versatiles-frontend/debian?label=)  | ![](https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/debian?label=)  | ✅ Includes [tini](https://github.com/krallin/tini) for proper signal handling |
| `scratch` | ![](https://img.shields.io/docker/v/versatiles/versatiles-frontend/scratch?label=) | ![](https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/scratch?label=) | ⚠️ No tini included. Use `docker run --init` if you need signal handling      |

**Signal Handling:**
The Alpine and Debian variants include tini as the init system, ensuring server containers respond correctly to termination signals (e.g., Ctrl-C in interactive mode) and shut down gracefully in under 1 second.

For the scratch variant, if you need proper signal handling, use Docker's `--init` flag:
```bash
docker run --init -p 8080:8080 -v "$(pwd)":/data versatiles/versatiles-frontend:scratch osm-vector.versatiles
```

## Resources

- **Server** — [versatiles‑rs](https://github.com/versatiles-org/versatiles-rs) (Rust)  
- **Dockerfiles** — [versatiles‑docker](https://github.com/versatiles-org/versatiles-docker)  
- **Front‑end** — [versatiles‑frontend](https://github.com/versatiles-org/versatiles-frontend) · [latest release](https://github.com/versatiles-org/versatiles-frontend/releases/latest/)  
- **Tile data** — <https://download.versatiles.org>

## About This Image

This image is built from the [`versatiles-frontend`](https://github.com/versatiles-org/versatiles-docker/tree/main/versatiles-frontend) directory in the [versatiles‑docker](https://github.com/versatiles-org/versatiles-docker) repository.

## License

MIT