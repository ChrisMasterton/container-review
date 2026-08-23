# Release Notes

## 2026-08-23

### Added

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
