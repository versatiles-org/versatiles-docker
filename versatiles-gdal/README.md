# Docker Image: versatiles/versatiles-gdal


A minimal, lightweight, production-ready Docker image for [VersaTiles](https://github.com/versatiles-org/versatiles-rs) with [GDAL](https://gdal.org/) support.  
This enables the VPL operation [`from_gdal_raster`](https://versatiles.org/versatiles-rs/vpl/from_gdal_raster.html), allowing VersaTiles to read raster formats such as GeoTIFF, JPEG2000, and others.

The image contains VersaTiles and the GDAL library it uses, not GDAL's command-line tools such as `gdalinfo` or `ogr2ogr`. For those, use one of [GDAL's own images](https://github.com/OSGeo/gdal/pkgs/container/gdal).

**Base image:** Debian Linux  
**Architectures:** `linux/amd64`, `linux/arm64`

## Quick Start

Pull and run the image:

```sh
docker run -it versatiles/versatiles-gdal
```

You can pass any [VersaTiles CLI arguments](https://github.com/versatiles-org/versatiles-rs?tab=readme-ov-file#usage).

For example, convert a GeoTIFF into map tiles:
```sh
echo 'from_gdal_raster filename=satellite.tif' > satellite.vpl
docker run -it --rm -v $(pwd):/data versatiles/versatiles-gdal convert satellite.vpl satellite.versatiles
```

## User

The container runs as root by default, so on Linux the files it writes belong to root. It doesn't need root: with `--user` it runs as you, and the files are yours:

```bash
docker run --rm --user "$(id -u):$(id -g)" -v $(pwd):/data \
  versatiles/versatiles-gdal \
  convert satellite.vpl satellite.versatiles
```

You must be able to write to the mounted folder. Create it before the first run, as Docker creates a missing one as root.

## Signal Handling

This image includes [tini](https://github.com/krallin/tini) as the init system, ensuring containers respond correctly to termination signals (e.g., Ctrl-C in interactive mode) and shut down gracefully in under 1 second.

## About

This Docker image is built from the [versatiles-org/versatiles-docker](https://github.com/versatiles-org/versatiles-docker) repository, specifically the [versatiles-gdal/](https://github.com/versatiles-org/versatiles-docker/tree/main/versatiles-gdal) subfolder.

## License

Distributed under the MIT License.