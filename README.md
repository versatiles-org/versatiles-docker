[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)

# VersaTiles Docker

Docker images for [VersaTiles](https://github.com/versatiles-org/versatiles-rs) - a fast map tile server. This repository contains Dockerfiles and GitHub workflows for building and publishing production-ready Docker images.

## Quick Start

Get up and running in seconds:

```bash
# Pull and run a map server with web frontend
docker run -p 8080:8080 -v $(pwd):/data \
  versatiles/versatiles-frontend:latest osm-vector.versatiles
```

Open http://localhost:8080/ in your browser to view your map.

## Prerequisites

- Docker installed ([Get Docker](https://docs.docker.com/get-docker/))

## Which Image Should I Use?

| Image                                               | Use Case                      | When to Choose                                                            |
|-----------------------------------------------------|-------------------------------|---------------------------------------------------------------------------|
| [**versatiles-frontend**](#versatiles-frontend)     | Map server with web interface | Best for most users - includes everything you need to serve and view maps |
| [**versatiles**](#versatiles)                       | Just the binary               | You only need the CLI tool or want the smallest possible image            |
| [**versatiles-server**](#versatiles-server)         | Map server with styles        | You run it behind your own proxy or on a hosting platform                 |
| [**versatiles-nginx**](#versatiles-nginx)           | Production deployment         | You need HTTPS certificates, caching and styles in one container          |
| [**versatiles-gdal**](#versatiles-gdal)             | Convert geodata formats       | You're working with geospatial data formats (GeoTIFF, Shapefile, etc.)    |
| [**versatiles-planetiler**](#versatiles-planetiler) | Generate Shortbread tiles     | You want fast OSM → Shortbread tile generation (planet or region)         |
| [**versatiles-tippecanoe**](#versatiles-tippecanoe) | Generate vector tiles         | You need to convert GeoJSON to vector tiles                               |

> [!WARNING]
> **`versatiles-tilemaker` is deprecated** and no longer built. Existing tags stay available on Docker Hub and GHCR but will not receive updates. Please migrate to [`versatiles-planetiler`](#versatiles-planetiler), which also renders the Shortbread schema:
>
> ```bash
> # before
> docker run --rm -v $(pwd)/result:/app/result versatiles/versatiles-tilemaker \
>   "https://download.geofabrik.de/europe/germany/bremen-latest.osm.pbf" bremen 8.6,53,9,53.2
> # after (result lands in ./planetiler/result/bremen.versatiles)
> docker run --rm -v $(pwd)/planetiler:/app/data versatiles/versatiles-planetiler \
>   --area bremen --name bremen
> ```

## Images

### Getting Started

#### `versatiles`

Minimal image containing only the [versatiles](https://github.com/versatiles-org/versatiles-rs) binary.

- **Supported OS:** Alpine, Debian, Scratch
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles)
- **Documentation:** [Detailed README](versatiles/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles)](https://hub.docker.com/r/versatiles/versatiles)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Alpine</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles/alpine?label=" alt="Docker Image version versatiles/alpine"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles/alpine?label=" alt="Docker Image size versatiles/alpine"></td>
</tr>
<tr>
	<td>Scratch</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles/scratch?label=" alt="Docker Image version versatiles/scratch"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles/scratch?label=" alt="Docker Image size versatiles/scratch"></td>
</tr>
<tr>
	<td>Debian</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles/debian?label=" alt="Docker Image version versatiles/debian"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles/debian?label=" alt="Docker Image size versatiles/debian"></td>
</tr>
</table>

**Example usage:**
```bash
# Download and crop map data to Paris
docker run -it --rm -v $(pwd):/data versatiles/versatiles:latest \
  convert --bbox-border 3 --bbox "2.224,48.815,2.47,48.903" \
  "https://download.versatiles.org/osm-vector/osm-vector.versatiles" "paris.versatiles"
```

#### `versatiles-frontend`

Map server bundled with the [versatiles-frontend](https://github.com/versatiles-org/versatiles-frontend) web interface.

- **Contains:** versatiles + web frontend
- **Supported OS:** Alpine, Debian, Scratch
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-frontend) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-frontend)
- **Documentation:** [Detailed README](versatiles-frontend/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-frontend)](https://hub.docker.com/r/versatiles/versatiles-frontend)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Alpine</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-frontend/alpine?label=" alt="Docker Image version versatiles-frontend/alpine"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/alpine?label=" alt="Docker Image size versatiles-frontend/alpine"></td>
</tr>
<tr>
	<td>Scratch</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-frontend/scratch?label=" alt="Docker Image version versatiles-frontend/scratch"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/scratch?label=" alt="Docker Image size versatiles-frontend/scratch"></td>
</tr>
<tr>
	<td>Debian</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-frontend/debian?label=" alt="Docker Image version versatiles-frontend/debian"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-frontend/debian?label=" alt="Docker Image size versatiles-frontend/debian"></td>
</tr>
</table>

**Example usage:**
```bash
# Serve tiles with web interface
docker run -d -p 8080:8080 -v $(pwd):/data:ro \
  versatiles/versatiles-frontend:latest osm-vector.versatiles
```

### Production

#### `versatiles-server`

Map server that also builds ready-to-use MapLibre styles, in every theme and language, with your public URL. For use behind your own proxy or on a hosting platform.

- **Contains:** versatiles, compiled with the feature `styles`
- **Supported OS:** Alpine
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-server) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-server)
- **Documentation:** [Detailed README](versatiles-server/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-server)](https://hub.docker.com/r/versatiles/versatiles-server)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Alpine</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-server/latest?label=" alt="Docker Image version versatiles-server"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-server/latest?label=" alt="Docker Image size versatiles-server"></td>
</tr>
</table>

**Example usage:**
```bash
# Serve tiles and styles, here for a server reached as https://maps.example.org
docker run -d -p 8080:8080 -v $(pwd):/data:ro \
  versatiles/versatiles-server:latest \
  --styles-base-url https://maps.example.org \
  --static https://github.com/versatiles-org/versatiles-frontend/releases/latest/download/frontend.br.tar.gz \
  osm-vector.versatiles
```

#### `versatiles-nginx`

Production-ready setup with nginx reverse proxy, automatic Let's Encrypt SSL certificates via certbot, and ready-to-use MapLibre styles for websites and native apps.

- **Contains:** versatiles, compiled with the feature `styles` + nginx + certbot
- **Supported OS:** Alpine
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-nginx) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-nginx)
- **Documentation:** [Detailed README](versatiles-nginx/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-nginx)](https://hub.docker.com/r/versatiles/versatiles-nginx)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Alpine</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-nginx/latest?label=" alt="Docker Image version versatiles-nginx"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-nginx/latest?label=" alt="Docker Image size versatiles-nginx"></td>
</tr>
</table>

### Tile Generation

#### `versatiles-gdal`

VersaTiles combined with [GDAL](https://gdal.org) for working with geospatial data formats.

- **Contains:** versatiles + GDAL
- **Supported OS:** Debian
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-gdal) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-gdal)
- **Documentation:** [Detailed README](versatiles-gdal/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-gdal)](https://hub.docker.com/r/versatiles/versatiles-gdal)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Debian</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-gdal/latest?label=" alt="Docker Image version versatiles-gdal"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-gdal/latest?label=" alt="Docker Image size versatiles-gdal"></td>
</tr>
</table>

#### `versatiles-planetiler`

Generate OpenStreetMap based vector tiles in the [Shortbread schema](https://shortbread-tiles.org) using [Planetiler](https://github.com/onthegomap/planetiler), with an interactive wizard.

- **Contains:** versatiles + planetiler (VersaTiles fork + Shortbread profile) + helper tools (aria2, curl, osmium)
- **Supported OS:** Debian
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-planetiler) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-planetiler)
- **Documentation:** [Detailed README](versatiles-planetiler/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-planetiler)](https://hub.docker.com/r/versatiles/versatiles-planetiler)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Debian</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-planetiler/latest?label=" alt="Docker Image version versatiles-planetiler"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-planetiler/latest?label=" alt="Docker Image size versatiles-planetiler"></td>
</tr>
</table>

**Example usage:**
```bash
# Interactive wizard (planet/region, format, filename)
# Mount one volume at /app/data for the cache, temp files and results.
docker run -it --rm -v $(pwd)/planetiler:/app/data \
  versatiles/versatiles-planetiler:latest

# Non-interactive: render a Geofabrik region
docker run --rm -v $(pwd)/planetiler:/app/data \
  versatiles/versatiles-planetiler:latest --area monaco
```

#### `versatiles-tippecanoe`

Create vector tiles from GeoJSON using [Felt's tippecanoe](https://github.com/felt/tippecanoe).

- **Contains:** versatiles + tippecanoe
- **Supported OS:** Alpine
- **Architectures:** AMD64, ARM64
- **Registries:** [GitHub Container Registry](https://github.com/versatiles-org/versatiles-docker/pkgs/container/versatiles-tippecanoe) | [Docker Hub](https://hub.docker.com/r/versatiles/versatiles-tippecanoe)
- **Documentation:** [Detailed README](versatiles-tippecanoe/README.md)

[![Docker Hub Pulls](https://img.shields.io/docker/pulls/versatiles/versatiles-tippecanoe)](https://hub.docker.com/r/versatiles/versatiles-tippecanoe)

<table>
<tr>
	<th>OS</th>
	<th>Version</th>
	<th>Image Size</th>
</tr>
<tr>
	<td>Alpine</td>
	<td><img src="https://img.shields.io/docker/v/versatiles/versatiles-tippecanoe/latest?label=" alt="Docker Image version versatiles-tippecanoe"></td>
	<td><img src="https://img.shields.io/docker/image-size/versatiles/versatiles-tippecanoe/latest?label=" alt="Docker Image size versatiles-tippecanoe"></td>
</tr>
</table>

## Updates

The images are rebuilt with the newest packages of their distribution:

- **with every VersaTiles release**, which also moves the version tag;
- **every Thursday**, all of them;
- **every day, as soon as the distribution has updates** for an image: on Alpine any update, on Debian and Ubuntu security updates. A daily check (`.github/workflows/rebuild-on-updates.yml`) rebuilds only the images that lack them.

A rebuild pushes the same tags again (`latest` and the current version). Pull the image again to get it, for example with `docker compose pull && docker compose up -d`. `versatiles-nginx` faces the internet, so update a server that runs it regularly, for example daily from cron.

## Documentation

- **VersaTiles Server:** [versatiles-rs](https://github.com/versatiles-org/versatiles-rs) - The core tile server implementation
- **Web Frontend:** [versatiles-frontend](https://github.com/versatiles-org/versatiles-frontend) - Interactive map viewer
- **Tile Data:** [download.versatiles.org](https://download.versatiles.org) - Pre-built tile datasets

## Contributing

Contributions are welcome! Please feel free to submit issues or pull requests.

## Support

- **Issues:** [GitHub Issues](https://github.com/versatiles-org/versatiles-docker/issues)
- **Main Project:** [VersaTiles Organization](https://github.com/versatiles-org)

## License

Distributed under the MIT License. See individual image directories for more details.
