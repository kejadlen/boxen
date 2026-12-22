# legacy-of-lunatic-kingdom

The NAS — "lolk" for short. A Beelink ME mini with three 2 TB NVMe
drives in RAID5, running Debian trixie on the tailnet. It hosts the
servers' restic repository and syncthing data, and is growing into
running services: caddy and an ESPHome builder today, immich and
jellyfin planned.

For first-time setup, see the [bootstrap README][readme]. lolk is
[moving to NixOS](legacy-of-lunatic-kingdom/2026-11-01-migrating-to-nixos.md)
to match imperishable-night.

[readme]: ../legacy-of-lunatic-kingdom/README.md

## Runtime model

All stateful data lives under `/mnt/data` (`data_dir` in `hosts.yml`);
each service gets a subdirectory there.

Containers run under Podman, managed by Quadlet: systemd generates a
service from each `.container` file in `/etc/containers/systemd/`, named
after the file (`caddy.container` becomes `caddy.service`).

Containers that talk to each other join the `legacy_of_lunatic_kingdom`
podman network, so they address each other by container name — caddy
will proxy `immich:2283`, not a published host port.

## Caddy

`legacy-of-lunatic-kingdom/caddy.yml` runs the `caddy-kejadlen` image,
which includes the tailscale plugin, so caddy itself joins the tailnet.
Each site gets a dedicated ts.net hostname through the `ts` snippet in
`templates/Caddyfile`: internal TLS, `bind tailscale/<name>`, and access
logging. Adding a site is a three-line site block.

The tailscale auth key is a podman secret (`caddy_tsauthkey`), injected
env-type as `TS_AUTHKEY`. The plugin reads the key only when registering
a new node; state persists under `caddy/data/tailscale`, so an expired
key does not disturb a running container. Rotating the key in sops
recreates the secret and restarts the service.

Secret conventions going forward: env-type secrets for consumers that
read environment variables, and the default mount-type
(`/run/secrets/<name>`) for consumers that read files, such as
`POSTGRES_PASSWORD_FILE` in immich's postgres.

The unit also caps memory at 1 GB — an unbounded caddy once took
lotus-land-story down with it — and publishes `:2019` so VictoriaMetrics
can scrape caddy's metrics endpoint.

## Services

| Service | How it runs | Defined by |
|---|---|---|
| caddy | Quadlet container | [caddy.yml][caddy] |
| ESPHome remote builder | Quadlet container | [esphome.yml][esphome] |
| syncthing | Debian package, `syncthing@syncthing.service` | [syncthing.yml][syncthing] |
| restic repository | sftp-only `restic` user | [main.yml][main] |
| node-exporter | Debian package, with apt and systemd collectors | [main.yml][main] |
| journal-upload | ships journald to VictoriaLogs at `https://logs` | [journal-upload.yml][journal] |
| unattended-upgrades | Debian package, security updates nightly, and Debian, Syncthing, and Tailscale updates weekly, rebooting at 05:00 when an upgrade needs it | [unattended-upgrades.yml][upgrades] |
| tailscale | Debian package | [tailscale.yml][tailscale] |

[caddy]: ../legacy-of-lunatic-kingdom/caddy.yml
[esphome]: ../legacy-of-lunatic-kingdom/esphome.yml
[syncthing]: ../playbooks/syncthing.yml
[main]: ../legacy-of-lunatic-kingdom/main.yml
[journal]: ../playbooks/journal-upload.yml
[upgrades]: ../playbooks/unattended-upgrades.yml
[tailscale]: ../playbooks/tailscale.yml

## ESPHome remote builder

Home Assistant's ESPHome add-on hands its firmware compiles to lolk
over ESPHome's [remote build][remote-build] peer link. lolk runs the
headless builder (`--remote-build-only`), which listens on TCP `:6055`
and serves no dashboard. The builder only compiles: the add-on uploads a
config bundle, downloads the firmware, and flashes the device itself, so
lolk never connects to the ESP devices.

The add-on doesn't advertise over mDNS, so pairing is manual. On first
start, the builder logs a fingerprint and a one-time pairing key to the
journal. In the add-on, go to **Pair with a build server**, enter
`192.168.10.11` (lolk's fixed IP in [`unifi.tf`](../unifi.tf)), port
6055, and the key, then check that both sides show the same
fingerprint. Pairing by the tailnet hostname couldn't reach the
builder from the add-on. The builder's identity lives in
`/mnt/data/esphome/config`, and wiping that directory means pairing
again. PlatformIO toolchains are cached in `/mnt/data/esphome/cache`.

The builder compiles with its own ESPHome version, so
`versions.esphome` in `host_vars` should match the add-on's version.

[remote-build]: https://github.com/esphome/device-builder#remote-build

## Observability

VictoriaMetrics on imperishable-night scrapes lolk over the tailnet:
node-exporter on `:9100`, syncthing on `:8384`, and caddy on `:2019`
(see [scrape.yml][scrape]). journald ships to VictoriaLogs through
journal-upload, which carries caddy's JSON access logs.

[scrape]: ../imperishable-night/scrape.yml

## Backup role

imperishable-night backs up daily into a restic repository on lolk,
over SFTP as the `restic` user, and prunes its own snapshots. The
repository also keeps lotus-land-story's snapshots from before it
retired. It's the only long-term copy of either host's backups.
The full flow lives in [backup.md][backup].

[backup]: backup.md
