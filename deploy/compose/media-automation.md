# Optional media automation

Add Sonarr (series), Radarr (movies), Prowlarr (indexers), Lidarr (music) and slskd
(Soulseek client) to an existing [Bolognesa deployment](README.md). For torrents, use
the [optional Transmission service](#optional-transmission) or your own client. Setup
in each application's web interface is manual. Bolognesa does not depend on these services or trigger rescans after their imports.

## Configure

1. Append `:media-automation.yaml` to `DEPLOY_COMPOSE_FILES` in the operator's
   `.env.deploy`. Keep the existing files and project name. For a base installation:

   ```make
   DEPLOY_COMPOSE_FILES=compose.yaml:media-automation.yaml
   ```

2. If you already installed this override: `media-automation.yaml` now requires
   `LIDARR_IMAGE`, `SLSKD_IMAGE` and the four slskd credentials below, and Compose
   (including `deploy-update`) fails until they are in the server's `.env`.

   Add the following to the **server's private `.env`**. Replace the image version
   placeholders with published tags, or use immutable `@sha256:…` references.
   Choose images supporting your server architecture; see the LinuxServer
   [Sonarr](https://docs.linuxserver.io/images/docker-sonarr/),
   [Radarr](https://docs.linuxserver.io/images/docker-radarr/) and
   [Prowlarr](https://docs.linuxserver.io/images/docker-prowlarr/) and
   [Lidarr](https://docs.linuxserver.io/images/docker-lidarr/) image documentation;
   slskd publishes [`slskd/slskd`](https://github.com/slskd/slskd/blob/master/docs/docker.md).

   ```dotenv
   SONARR_IMAGE=lscr.io/linuxserver/sonarr:<version-tag>
   RADARR_IMAGE=lscr.io/linuxserver/radarr:<version-tag>
   PROWLARR_IMAGE=lscr.io/linuxserver/prowlarr:<version-tag>
   LIDARR_IMAGE=lscr.io/linuxserver/lidarr:<version-tag>
   SLSKD_IMAGE=slskd/slskd:<version-tag>
   SLSKD_USERNAME=<web-interface-user>
   SLSKD_PASSWORD=<web-interface-password>
   SLSKD_SLSK_USERNAME=<soulseek-account>
   SLSKD_SLSK_PASSWORD=<soulseek-password>
   MEDIA_AUTOMATION_DATA_PATH=/srv/media-data
   MEDIA_AUTOMATION_CONFIG_PATH=/srv/bolognesa/media-config
   MEDIA_AUTOMATION_PUID=1000
   MEDIA_AUTOMATION_PGID=1000
   ```

   These paths and IDs are examples. Use a non-root media user and a group with
   access to downloads and final libraries. Coordinate permissions with the download
   client; the services use umask `002` (slskd runs directly as that UID/GID). Avoid
   recursive ownership changes to existing media.

3. Pre-create `sonarr`, `radarr`, `prowlarr`, `lidarr` and `slskd` directories under
   `MEDIA_AUTOMATION_CONFIG_PATH`, writable by that UID/GID. Keep this directory
   private and outside the media tree: it stores databases, API keys and credentials.
   Docker rejects missing bind sources instead of creating directories automatically.

4. Set `MEDIA_AUTOMATION_DATA_PATH` to the existing common parent of downloads and
   final libraries. Every service except Prowlarr mounts it once at `/data`, for example:

   ```text
   /srv/media-data/       -> /data
     downloads/          -> /data/downloads
     movies/             -> /data/movies
     series/             -> /data/series
     music/              -> /data/music
   ```

   Use your existing directory names. One common filesystem/mount allows hardlinks
   and avoids duplicating downloaded data; different shares or datasets may still
   prevent linking. Choose the narrowest usable parent. Bolognesa retains its existing
   read-only mounts and internal library paths; its final folders must refer to the
   same host directories. See [Servarr's storage guide](https://wiki.servarr.com/en/sonarr/installation/docker).

## Start and connect

```sh
make deploy-media-up
make deploy-media-status
```

`deploy-media-up` uploads the selected recipe, runs deployment preflight, pulls the
five images and starts only these services. It does not restart or migrate
Bolognesa/PostgreSQL. Container status alone does not verify setup or importing.

The panels bind to `127.0.0.1` by default: Sonarr on 8989, Radarr on 7878, Prowlarr
on 9696, Lidarr on 8686 and slskd on 5030. For an SSH deployment, forward them from
the operator machine:

```sh
ssh -N -L 8989:127.0.0.1:8989 -L 7878:127.0.0.1:7878 -L 9696:127.0.0.1:9696 -L 8686:127.0.0.1:8686 -L 5030:127.0.0.1:5030 user@server.local
```

Open `http://localhost:8989`, `:7878`, `:9696`, `:8686` and `:5030` the same way.
Alternatively, set `MEDIA_AUTOMATION_BIND_IP` to a private LAN/Tailscale interface.
The exceptions are the Soulseek listen port (`SLSKD_LISTEN_PORT`, default 50300/TCP)
and the Transmission peer port (see [Optional Transmission](#optional-transmission)),
published on all interfaces because peers must reach them: forward them on the router/NAS.

To reach panels bound to a LAN IP from your tailnet, proxy them with
[`tailscale serve`](https://tailscale.com/kb/1312/serve) on the server instead of
changing the bind address:

```sh
for port in 8989 7878 9696 8686 5030; do
  tailscale serve --bg --http=$port http://<lan-ip>:$port
done
tailscale serve status
```

Open `http://<server>.<tailnet>.ts.net:8989` (and `:7878`, `:9696`, `:8686`, `:5030`)
by name; the Tailscale IP returns 404 because Serve routes by hostname. This needs
MagicDNS. Use `--http`, not `--https`: the panels redirect to an `http://` login URL
on the same port, which fails against an HTTPS listener. The WireGuard tunnel still
encrypts the traffic. Binding directly to the Tailscale IP also works, but the
containers fail to start if Docker comes up before `tailscaled`. On QNAP, the
Tailscale package is not on `PATH`; call it as
`/share/CACHEDEV1_DATA/.qpkg/Tailscale/tailscale`.
Complete authentication setup in each panel; keep access within a trusted private
network. All services use bridge networking even if Bolognesa uses host mode.

1. In Sonarr and Radarr, add and test the download client: `transmission`, port 9091,
   for the optional service. `localhost` refers to the container itself. For an external
   containerized client, join Sonarr/Radarr to its network with a private
   `*.local.yaml` override, keeping their `default` network.
2. If the client reports a different download path, configure **Remote Path Mapping**
   in both applications. For example, map its `/downloads/` to `/data/downloads/`.
   The host must match the download-client configuration. This translates paths;
   it does not mount or move files.
3. Set final roots to the existing `/data/series` and `/data/movies` equivalents.
   Use distinct download categories, enable hardlink imports, and leave completed
   download removal disabled while verifying continued seeding.
4. In Prowlarr, add your indexers and connect Sonarr at `http://sonarr:8989` and
   Radarr at `http://radarr:7878`, using their API keys. The Prowlarr URL visible to
   those apps is `http://prowlarr:9696`. Internal ports stay the same when published
   ports change. Prowlarr syncs indexers; download clients are configured separately.
5. In Prowlarr also add Lidarr at `http://lidarr:8686`. Lidarr cannot use slskd
   directly: search from the slskd interface, or use the optional
   [Soularr](https://github.com/mrusse/soularr), outside this stack, which sends
   Lidarr's wanted list to slskd. For Lidarr to import the results, set its root
   folder to `/data/music`; slskd's downloads folder (`SLSKD_DOWNLOADS_DIR`, default
   `/data/downloads/soulseek`) lives under the same `/data`. slskd shares
   `SLSKD_SHARED_DIR` (default `/data/music`): Soulseek expects users to share files.

Verify a controlled download, import, continued seeding and Bolognesa playback after
an explicit library scan. Compare device/inode numbers to confirm actual hardlinks.
Test the download-client connection again after changing upstream images.

## Optional Transmission

Append `:transmission.yaml` to `DEPLOY_COMPOSE_FILES`, with or without
`media-automation.yaml`. In the server's `.env` set `TRANSMISSION_IMAGE` (a pinned
LinuxServer image), `TRANSMISSION_CONFIG_PATH`, `TRANSMISSION_RPC_USERNAME`,
`TRANSMISSION_RPC_PASSWORD`, `MEDIA_AUTOMATION_DATA_PATH`, `MEDIA_AUTOMATION_PUID`,
`MEDIA_AUTOMATION_PGID`, `MOVIES_PATH` and `SERIES_PATH`. Pre-create the directories.
Then start it by name:

```sh
make deploy-media-up MEDIA_SERVICES=transmission
```

The data path is mounted at `/media`, and the movie and series libraries at
`/media/Peliculas` and `/media/Series`. On a new installation, set the download
directory to a folder under `/media`; incomplete downloads are kept there too, because
the separate incomplete directory is disabled on every start. For Sonarr/Radarr,
map `/media/` to `/data/` with Remote Path Mapping.

Sonarr and Radarr reach it at `http://transmission:9091`. Containers from other Compose
projects can do the same by joining the external network `bolognesa_transmission`.
The web interface is published only on host loopback (`TRANSMISSION_RPC_PORT`, default
9091); use an SSH tunnel. The peer port 51413 (TCP and UDP) is published on all interfaces
because peers must reach it: forward it on the router/NAS.

## Operate and back up

```sh
make deploy-media-logs
make deploy-media-stop
```

By default these commands affect only the five automation services; they preserve data.
Set `MEDIA_SERVICES` to a space-separated list to choose others, also for `deploy-media-up`.
Ordinary Bolognesa releases do not update them; `deploy-stop` stops only Bolognesa
and PostgreSQL. Stop the optional services before removing their Compose override.

Before changing their images, stop them and privately back up all configuration
directories, image references and private overrides. Keep a copy off the server.
Then use `deploy-media-up` to start/update them. For recovery, stop the services and
restore matching configurations and images: older images may not read upgraded
databases. Bolognesa's PostgreSQL backups do not include these service configurations.

Optional runtime settings: `MEDIA_AUTOMATION_TZ` (default `Etc/UTC`),
`SONARR_PORT`/`RADARR_PORT`/`PROWLARR_PORT`/`LIDARR_PORT`/`SLSKD_PORT`, and
per-service `*_MEMORY_LIMIT`/`*_CPUS` (default 512 MiB and one CPU each). Existing
`LOG_MAX_SIZE`/`LOG_MAX_FILES` apply.
Resource defaults are initial budgets, not measured hardware requirements.
