# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `Live`, which shows a hub in a Phoenix LiveView, its JavaScript hook and `examples/demo.exs`. It adds `phoenix_live_view` as a dependency.
- Added `Window`, `Summary`, `Frame`, `Hub`, and `Error` modules for bucketed rolling-window metric aggregation and flow-controlled subscriber frame delivery.
- Initial project structure from the factory utility template.

### Fixed

- A series that stops receiving updates is sent again as its window empties. Before, subscribers kept its last rate forever.
