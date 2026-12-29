# OpenAV device microservice images

Container images of the [Dartmouth-OpenAV](https://github.com/Dartmouth-OpenAV) device microservices, built on the [OpenAPI framework fork](https://github.com/mefranklin6/microservice-framework/tree/openapi). The device drivers are Dartmouth's, unmodified. The framework gives them a documented HTTP API that any control system can use:

- Register a device once; credentials never go in a URL.
- An OpenAPI document at `/openapi.json`.
- Optional waits for the real device value, and optional WebSocket push updates.

## Images

Each driver is published as `ghcr.io/mefranklin6/microservice-<device>`:

| Tag | Meaning |
|---|---|
| `latest` | Newest build |
| `fw-<version>` | Newest build on that framework version |
| `fw-<sha>-drv-<sha>` | One exact framework and driver commit |

Drivers: apc-pdu, attero-tech-bt, biamp-tesira-dsp, crestron-dm-switcher, extron-sis, global-cache, kramer-switcher, monitoring, nec-fpd, pjlink, qsc-core-dsp, roku-fpd, rs232-extron, shure-dsp, sony-cgi, sony-fpd, visca-ip, waveshare-modbus-poe-eth-relay.

## Running one

```sh
docker run -d -p 8080:80 \
  -e DEVICES_JSON='[{"id":"projector1","host":"10.0.0.20","password":"secret"}]' \
  ghcr.io/mefranklin6/microservice-pjlink

curl http://localhost:8080/devices/projector1/power?wait=5000
```

See the [framework README](https://github.com/mefranklin6/microservice-framework/tree/openapi) for the API and settings.

## Running a campus

`deploy/` runs every driver for a whole campus on one or more Linux hosts with Docker Compose 2.24 or later. Each host runs:

- Several replicas of each driver, each knowing every device.
- An HAProxy gateway. Each control processor sticks to one replica, chosen by its IP address, so a device is normally polled by one replica.
- keepalived, when there is more than one host. It holds a virtual IP on one host and moves it when that host or its gateway fails.

Clients use `http://<virtual IP>/<driver>/...`, e.g. `http://10.0.0.50/pjlink/devices/room101-projector/power`. Every host can reach every host's replicas, so the campus keeps working down to the last host, as long as each host has enough replicas to carry the campus alone.

To set it up:

1. List the drivers and their replica counts in `deploy/drivers.yml`, and the hosts in `deploy/hosts.yml`. One host is fine.
2. Put each driver's devices in `deploy/devices/<driver>.json` (see `pjlink.json.example`). Use `passwordEnv` for passwords.
3. Copy `deploy/.env.example` to `.env` and set `API_KEY` and the passwords.
4. Run `python3 deploy/generate.py` (needs `pip install pyyaml`). It writes `deploy/out/<host>/` for each host.
5. Copy `out/<host>/`, `devices/`, `.env` and `update.sh` to the same folder on each host, and run `docker compose up -d` there.

To add or change devices, edit the devices file and copy it to every host. The microservices pick up the change within 30 seconds.

To update images, run `update.sh` on one host at a time. It recreates changed replicas one by one, waiting for each to answer before the next.

Useful while running:

- Each response carries `X-OpenAV-Replica`, naming the replica that answered.
- `curl http://127.0.0.1:8404` on a host shows the gateway's view of every replica.
- `/<driver>/status` and `/<driver>/metrics` show one replica's devices, queue and call counts.

Keep new drivers at the end of `drivers.yml`: replica ports are numbered in file order.

## How the images are built

The workflow in `.github/workflows/build.yml` performs the following for each driver:

1. Checks out `Dartmouth-OpenAV/microservice-<device>`.
2. Stops if the driver's own Dockerfile changed since it was last reviewed (see below).
3. Applies any patches in `patches/<device>/`.
4. Checks out the framework fork in place of the driver's framework submodule.
5. Builds with this repository's `Dockerfile` and runs the driver's tests, if it has any.
6. Pushes the image to GHCR.

It runs on every push, weekly to pick up Dartmouth's driver fixes, and on demand. On demand, it can build against any framework branch, tag or commit.

Images are distroless and run as a non-root user. Drivers that run system tools get an Alpine image instead: `monitoring` (for `ping`).

### When a driver's Dockerfile changes

The drivers' own Dockerfiles aren't used, but a change to one can mean the driver needs something new to build or run. `dockerfile-hashes.txt` records each one as last reviewed, and that driver's build fails when it changes. To accept the change:

1. Read the driver's Dockerfile commits, linked from the error.
2. Carry anything it needs into `Dockerfile` or the workflow.
3. Set the new hash in `dockerfile-hashes.txt`.

### Patches

A fix to a driver that Dartmouth hasn't merged yet can go in `patches/<device>/` as a `git diff` file. It's applied before every build of that driver. Delete it once Dartmouth merges the fix.

To build one image locally:

```sh
git clone https://github.com/Dartmouth-OpenAV/microservice-pjlink driver
git clone -b openapi https://github.com/mefranklin6/microservice-framework driver/source/microservice-framework
rm -rf driver/source/microservice-framework/.git
docker build -f Dockerfile --build-arg DRIVER=microservice-pjlink -t microservice-pjlink driver
```

## License

The drivers and the framework are © Trustees of Dartmouth College, licensed GPL-3.0-or-later. Each image carries the license texts in `/licenses`, and the source of everything in it is public: the driver repositories, the framework fork and this repository.
