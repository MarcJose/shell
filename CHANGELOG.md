# Changelog

All notable changes to shell. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.0] - 2026-12-26

### Added

- Automatic updates to GPG-signed release tags only.
- Installations with the old self-updating profiles switch to the new version on their own.
- Modular machine setup for Ubuntu 26.04 and WSL, and a two-step setup for Windows 11.

### Changed

- One shared zsh configuration for Arch, Ubuntu and WSL, linked from a local clone.
- Comments, messages and documentation are in English.

### Removed

- The copies in `archlinux/`, `ubuntu/` and `wsl-ubuntu/`; only a link for the switch is left there.
