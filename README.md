<div align="center">
  <h1>Pairo</h1>
  <p><strong>Local-first AI pair orchestrator for your terminal.</strong></p>
  <p>Bring AI planning and coding-agent execution into one terminal workflow — with clear approval controls, workspace boundaries, and OS-native secret protection.</p>
  <p>
    <a href="https://github.com/redabelyazid21-rgb/pairo/releases/latest"><img src="https://img.shields.io/github/v/release/redabelyazid21-rgb/pairo?style=flat-square&label=version" alt="Latest release"></a>
    <img src="https://img.shields.io/badge/Node.js-%3E%3D26.4.0-339933?style=flat-square&logo=nodedotjs&logoColor=white" alt="Node.js 26.4.0 or newer">
    <img src="https://img.shields.io/badge/Windows-tested-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows tested">
    <img src="https://img.shields.io/badge/macOS%20%26%20Linux-preview-555555?style=flat-square" alt="macOS and Linux preview">
    <a href="./SECURITY.md"><img src="https://img.shields.io/badge/secrets-OS--protected-black?style=flat-square" alt="OS-protected secrets"></a>
  </p>
</div>

---

## Work with two AI roles. Stay in control.

Pairo connects a Chat AI for planning and review with a coding agent that works in your project. It gives you one terminal workspace to coordinate the work, inspect progress, and decide how operations are approved.

### Why Pairo?

- **Separate planning from execution** — use a Chat AI to shape the task and a coding agent to carry out the implementation.
- **Choose your approval mode** — switch between Manual and Automatic execution, with per-agent approval requirements for operations that need your decision.
- **Keep work scoped** — configure the active project workspace and control which project context is exposed to integrations.
- **Protect credentials with the OS** — use Windows DPAPI, macOS Keychain, or Linux Secret Service. Unsupported platforms fail closed; there is no plaintext credential fallback.
- **Update with integrity checks** — verify release archives with SHA-512, stage versioned installs, and preserve rollback if the new version fails its readiness check.

## Quick start

**Requirements:** Node.js 26.4.0 or newer.

### 1. Install

**Windows (PowerShell) — tested**

```powershell
irm https://raw.githubusercontent.com/redabelyazid21-rgb/pairo/main/install.ps1 | iex
```

**macOS / Linux — Preview**

```bash
curl -fsSL https://raw.githubusercontent.com/redabelyazid21-rgb/pairo/main/install.sh | sh
```

### 2. Configure your pair

Open a terminal in your project folder, then run:

```bash
cd C:\workspace\demo-app
pairo init
```

The setup prompts you to choose a supported Chat AI integration and a coding-agent integration. Secret input is hidden while you enter credentials, which are saved through the operating-system secret store.

### 3. Launch

```bash
pairo
```

Run diagnostics at any time with:

```bash
pairo doctor
```

## Terminal commands

| Command | What it does |
| --- | --- |
| `pairo` | Open the interactive terminal in the current workspace |
| `pairo init` | Configure a Chat AI integration and coding agent |
| `pairo doctor` | Run read-only environment and integration diagnostics |
| `pairo web` | Start the local web interface |
| `pairo restart` | Gracefully restart the active instance |
| `pairo update` | Check, stage, and apply an available release |
| `pairo update --check` | Check for updates without changing installed files |
| `pairo --help` | Show available commands |
| `pairo --version` | Show the installed version |

## Release integrity

Every GitHub Release includes:

- `pairo-VERSION.tgz` — compiled package archive
- `release.json` — package version and runtime metadata
- `SHA512SUMS` — SHA-512 digests used by the installer and updater

Verify the published checksums before installing an archive. See [SECURITY.md](./SECURITY.md) for the vulnerability-reporting policy.

## Platform support

- **Windows:** tested for v0.1.0, including installation, current-user ACL protection, CLI startup, diagnostics, and GitHub Releases update checks.
- **macOS and Linux:** Preview. The installers are available for early evaluation; the full native-platform verification matrix is still in progress.

---

<p align="center">
  <sub>Built for developers who want AI collaboration in the terminal without giving up control of their workspace.</sub>
</p>
