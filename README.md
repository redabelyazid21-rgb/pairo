# Pairo — Public Distribution

This repository is the public distribution surface for Pairo. It is intentionally separate from the private UACP source repository.

## Repository contents

- Installers for macOS/Linux and Windows
- Release notes and security reporting instructions
- Versioned compiled release archives and SHA-512 manifests

It does **not** contain UACP TypeScript source, tests, source maps, internal engineering documents, or private repository history.

## Requirements

Node.js 26.4.0 or newer is required.

## Install

macOS / Linux:

```sh
curl -fsSL https://raw.githubusercontent.com/redabelyazid21-rgb/pairo/main/install.sh | sh
```

Windows PowerShell:

```powershell
irm https://raw.githubusercontent.com/redabelyazid21-rgb/pairo/main/install.ps1 | iex
```

Both installers verify SHA-512 before extracting a release and install each version into an immutable version directory. They initialize the Pairo active-version pointer without changing UACP user settings or workspace state.

## Commands

Run `pairo --help` after installation. Use `pairo doctor` to inspect the local runtime and `pairo update --check` to perform a read-only release check.

## Release verification

Each GitHub Release provides:

- `pairo-VERSION.tgz`: npm-compatible package archive
- `release.json`: package/version/engine metadata and archive filename
- `SHA512SUMS`: SHA-512 digest for each release asset

Never install an archive whose digest does not match `SHA512SUMS`.

## Project boundary

The UACP source repository is private and remains the source of truth. Only compiled distribution packages and the materials explicitly listed above are published here.


## Platform support

Windows is fully tested for this v0.1.0 release. macOS and Linux installers are Preview and have not completed the full platform verification matrix yet.
