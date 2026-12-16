# Container Review

Container Review is a small native macOS utility for inspecting local Docker
containers and listening local TCP ports. It is built with SwiftUI and is
especially handy on machines where Docker runs through Colima instead of Docker
Desktop.

The app gives you a lightweight desktop view of what is running, which project
or Compose service a container belongs to, and which local processes are
listening on TCP ports.

## Features

- Groups Compose services into project workspaces with aggregate running and health status.
- Shows each project's services and published endpoints in one cockpit view.
- Remembers a user-selected app endpoint per project for one-click browser access.
- Loads a bounded 100-line log tail only when a project's service is expanded.
- Refreshes the active data source every 4 seconds while the window is open. Projects, Containers, Running, and All share the same container snapshot.
- Provides a menu-bar shortcut to reopen the single app window.
- Shows container name, image, state, status, creation age, ports, and Compose labels.
- Displays richer metadata from `docker inspect` when you select a container.
- Shows bounded logs with `docker logs --tail <N> --timestamps`.
- Keeps log following off by default. When enabled, new output streams into the
  selected container's bounded log tail. Snapshots and streams retain at most
  1 MiB of log data and 64 KiB per line. A marker indicates size truncation.
  Follow batches screen updates at 100 ms intervals.
- Offers “Open as HTTP” for a chosen TCP binding or listener; the app does not infer its protocol.
- Opens a new Ghostty shell at a selected Compose container's reported host working directory.
- Stops only the selected container with `docker stop <container-id>` and verifies the stopped state.
- Shows listening local TCP ports from the OS without actively scanning ports.
- Shows each listener’s command, PID, user, address, and port, with copy and browser actions.
- Warns on every page once the Mac has been up 30 days, with the date macOS's 32-bit
  millisecond TCP clock wraps (49.7 days of uptime). After the wrap, TIME_WAIT sockets
  can stop expiring until the Mac restarts. The Ports view adds a more specific warning
  when at least a quarter of the ephemeral port range on one local address is in TIME_WAIT.

## Requirements

- macOS 14 or newer.
- Swift 6 toolchain.
- Docker CLI available locally.
- Optional: Colima, if you use Colima as the Docker backend.
- Optional: Ghostty 1.3 or newer, for opening a shell from a container's Compose working directory.

Container Review searches common Homebrew and system paths for Docker and
`lsof`, then falls back to the environment’s PATH. The Ports view uses `lsof`
to ask macOS for listening TCP sockets.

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
and stop actions. The Ports view shells out to `lsof -nP -iTCP -sTCP:LISTEN`,
and to `netstat -an -p tcp` to count TIME_WAIT sockets; it does not probe or
connect to ports. The Ports view is read-only: a matching
port number does not establish which container owns a listener. To stop a
container, select it in the Containers view.

The destructive action in the UI is scoped to the target container: stopping a
container reads its shutdown grace period with `docker inspect`, calls
`docker stop` with that container's ID, and verifies the result with another inspection.
If the stop command times out, the app checks Docker and refreshes inventory
without sending a second stop. Docker may still be shutting the container down.

## Development

Useful commands:

```bash
swift build
swift test
swift run
./scripts/build-app.sh
./scripts/install.sh
./package-release.sh
```

The Docker lifecycle test is opt-in and uses a locally cached image containing
`/bin/sh`. It creates two isolated containers, verifies selection, stdout/stderr
logs and stopping, then removes them and their anonymous volumes:

```bash
CONTAINER_REVIEW_TEST_IMAGE=mongo:7 swift test
```

Inspection state belongs to one immutable container ID. Keep async details,
logs, and actions bound to that ID; list selection must never retarget an
in-flight command. Command failures and malformed Docker records must remain
visible errors, not empty successful results.

### Architecture

- `ContainerReviewCore` contains grouping, port parsing, runtime and health
  classification, pressure calculations and other deterministic rules.
- `ContainerReview/Services` owns subprocesses and Docker, macOS and Ghostty
  adapters. The list template requests Compose labels individually as JSON.
- `Models/ContainerInventory.swift` builds an immutable snapshot off the main
  actor once per successful list request. Both views use its project groups,
  endpoint indexes, container sort orders and ID lookups.
- `State` coordinates requests and selections. `App`, `Features` and `Shared`
  contain navigation, feature views and reusable components.

### State models

`ContainerStore.swift` owns the inventory, selections, refresh/stop coordination,
alerts, and saved endpoint preferences. `ContainerInspection.swift` owns details,
logs, and following for one immutable container ID. Selections and alert messages use optional values. Workflows with
overlapping requests have explicit transition rules.

| ID | Workflow | Model and current transitions |
| --- | --- | --- |
| M01 | List polling | `PollingLoop`: refreshing → waiting 4 seconds → refreshing. The task is keyed by data source, so Projects and Containers share its cadence. |
| M02 | Shared refresh | `ActiveRefreshState`: idle → scheduled(task) → refreshing(source, task) → idle. Concurrent requests await that task; a different active data source queues the next pass. |
| M03 | Container inventory | `LoadState<ContainerInventory>`: settled → loading(previous outcome) → settled(value/error). Projects and Containers share this inventory. |
| M04 | Listener inventory | `LoadState<[LsofListener]>`, independent of the pressure measurement. |
| M05 | Socket pressure | `LoadState<SocketPressure>`, loaded after listeners during a Ports refresh. |
| M06 | Container details | `DetailRefreshState`: idle → loading → idle, or loading → reloadPending → loading. Pending refreshes discard the superseded outcome. |
| M07 | Log tail | `LogRefreshState`: idle → loading(tail) → idle. If the current tail differs at completion, discard the outcome and load the latest tail. Same-tail duplicate requests return immediately. |
| M08 | Log following | `LogFollowingState`: off ↔ following. One cancellable Docker stream maintains the selected tail. A tail change or manual refresh restarts it. A disconnected stream retries with bounded backoff while the container is active. |
| M09 | Project log disclosure | A local Boolean tracks expansion. Every expansion requests a bounded 100-line tail. |
| M10 | Stop container | `ContainerStopState`: idle → waitingForRefresh → stopping → verifying → reloading → idle. Command/verification errors present the action alert and release the stop gate. |
| M11 | Open shell | `ShellLaunchState`: idle → opening(directory) → idle. Directory availability is derived; duplicate launches are rejected while opening. Both headers use this model. |
| M12 | Action alert | An optional message is cleared on dismissal. A later failure replaces the message. |
| M13 | Command execution | `CommandExecution`: prepared → running → exited → completed, with a separate launchFailed outcome. One worker drains both pipes before completion. A deadline ends a stuck command. |
| M14–M16 | Project/container/listener selection | Each list has an optional selected ID. Snapshot reconciliation clears missing IDs; container scope also reconciles container selection. Search does not reconcile selection. |
| M17 | Saved app endpoint | `ProjectEndpointPreferences` handles choice and persistence. `ProjectEndpointResolution` derives unavailable, needsChoice, or resolved(saved/legacy/automatic) from the current project snapshot. |

Behavioral details preserved by these transitions:

- Loading retains the last value or error until a current request completes.
  A failed load clears its previous value; a successful empty result clears its error.
- Stopping blocks new refreshes and waits for an older snapshot to finish. The
  successful stop reloads containers even if the user switches to Ports. It changes
  scope to All only if the stopped container is still selected after verification.
- The refresh indicator belongs to `refreshActive`; the stop workflow's final
  inventory reload does not turn it on. Failure of that reload is a list error,
  separate from a failed stop or failed verification.
- A log-follow task terminates and reaps its Docker subprocess on cancellation.
  Other commands finish even after caller cancellation, subject to a 15 second
  deadline (60 seconds for Ghostty automation). Stop allows 45 seconds or the
  configured grace period plus 15 seconds, whichever is greater, up to 5 minutes.
  An unspecified or infinite grace period uses the 45 second client deadline.
- Endpoint preferences retain the JSON dictionary format. New choices store
  the host port alongside the stable service binding. Exact matches win, then
  a unique stable binding can follow a changed port. Ambiguous choices require
  a new selection. Earlier stable and loopback keys remain readable. A sole
  eligible endpoint can be used without overwriting a missing saved choice.

Presentation is derived through `ListPresentationState`, `SystemWarningState`,
the core container/project status enums, and the uptime/pressure states. Docker
continues to own container runtime transitions. The existing navigation, scope,
and sort enums remain the UI's explicit choices.

`swift test` covers refresh coalescing and view switches, stop ordering and target
identity, stale completions, cancellation, failure/retry behavior, selection
reconciliation, endpoint restoration, output draining, and status precedence.
The live Docker lifecycle test remains opt-in as described above.

The generated build products live under `.build/` and are intentionally ignored
by git. Local release zips live under `dist/`, which is also ignored.

## License

MIT No Attribution. See [LICENSE](LICENSE).
