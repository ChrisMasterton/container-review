# Container Review

Container Review is a small native macOS utility for inspecting local Docker
containers and listening local TCP ports. It is built with SwiftUI and is
especially handy on machines where Docker runs through Colima instead of Docker
Desktop.

The app gives you a lightweight desktop view of what is running, which project
or Compose service a container belongs to, which host ports are listening, and
whether a listener appears to be Docker-backed or a host process.

## Features

- Groups Compose services into project workspaces with aggregate running and health status.
- Shows each project's services and published endpoints in one cockpit view.
- Remembers a user-selected app endpoint per project for one-click browser access.
- Loads a bounded 100-line log tail only when a project's service is expanded.
- Refreshes the local container list every 4 seconds.
- Shows container name, image, state, status, creation age, ports, and Compose labels.
- Displays richer metadata from `docker inspect` when you select a container.
- Shows bounded logs with `docker logs --tail <N> --timestamps`.
- Keeps log following off by default; when enabled, the selected container's log
  tail refreshes every 2 seconds.
- Opens mapped HTTP ports in the browser when Docker reports host bindings.
- Opens a new Ghostty shell at a selected Compose container's reported host working directory.
- Stops only the selected container with `docker stop <container-id>` and verifies the stopped state.
- Shows listening local TCP ports from the OS without actively scanning ports.
- Labels listening ports as Docker-backed when they match a running container's published host port.
- Closes a selected port with confirmation: Docker-backed ports stop the publishing container, while host-process ports send `SIGTERM` to the owning PID.

## Requirements

- macOS 14 or newer.
- Swift 6 toolchain.
- Docker CLI available locally.
- Optional: Colima, if you use Colima as the Docker backend.
- Optional: Ghostty 1.3 or newer, for opening a shell from a container's Compose working directory.

Container Review searches common Homebrew Docker and Colima paths first, then
falls back to `env docker` and `env colima`. The Ports view uses `lsof` to ask
macOS for listening TCP sockets.

Opening a Ghostty shell uses Ghostty's macOS Automation support. macOS may ask
you to allow Container Review to control Ghostty the first time you use it.

## Run From Source

```bash
swift run
```

Or use the helper script:

```bash
./run.sh
```

## Download A Release

Download the latest `ContainerReview-*-macOS.zip` from the
[GitHub releases page](https://github.com/ChrisMasterton/container-review/releases),
unzip it, and move `Container Review.app` wherever you keep local apps.

The packaged app is currently unsigned and not notarized. macOS may ask you to
confirm that you want to open it. You can also build from source if you prefer
to run a local build.

## Install From Source

```bash
./scripts/install.sh
```

This builds the app bundle and installs it to `/Applications`. To install
somewhere else, set `INSTALL_DIR`, for example:

```bash
INSTALL_DIR="$HOME/Applications" ./scripts/install.sh
```

## Build A macOS App Bundle

```bash
./scripts/build-app.sh
open ".build/Container Review.app"
```

The build script compiles the release executable, generates a native app icon,
and writes a clickable `.app` bundle to `.build/Container Review.app`.

To create a release zip locally:

```bash
./package-release.sh
```

This reads the default version from `VERSION`, writes
`dist/ContainerReview-0.1.1-macOS.zip`, and creates a matching SHA-256 file.
Pass another version if you are preparing a different release:

```bash
./package-release.sh v0.1.1
```

## Safety And Privacy

Container Review is local-only. It does not send container information anywhere.
It shells out to the local Docker CLI for container lists, inspection data, logs,
and stop actions. The Ports view shells out to `lsof -nP -iTCP -sTCP:LISTEN`;
it does not probe or connect to ports. Closing a host-process port sends
`SIGTERM` to the owning PID after confirmation.

The destructive action in the UI is scoped to the target container: stopping a
container calls `docker stop` with that container's ID and then verifies the
post-stop state with `docker inspect`.

## Development

Useful commands:

```bash
swift build
swift run
./scripts/build-app.sh
./scripts/install.sh
./package-release.sh
```

The generated build products live under `.build/` and are intentionally ignored
by git. Local release zips live under `dist/`, which is also ignored.

## License

MIT No Attribution. See [LICENSE](LICENSE).
