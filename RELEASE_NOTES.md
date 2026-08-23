# Release Notes

## 2026-08-23

### Added

- Added a Project Cockpit that groups Compose services by project and working
  directory, with aggregate health, endpoints, workspace actions, and lazy
  per-service log tails.
- Added a remembered primary app endpoint per project for one-click browser access.
- Added a Ports view for listening local TCP ports, with Docker or host-process
  attribution and confirmation before closing a selected listener.
- Added an Open Shell action that launches Ghostty in a selected Compose
  container's reported host working directory.

## v0.1.1 - 2026-07-07

### Fixed

- Stopping a container now verifies Docker's post-stop state before reporting success.

### Improved

- Added the source install helper and moved app bundle builds under `scripts/`.
- Release packages now stamp the app bundle with the current release version from `VERSION`.
