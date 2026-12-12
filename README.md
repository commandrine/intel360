# Intel360 by Commandrine

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.3 — Secure by Default**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

It enables cybersecurity professionals, researchers and organisations to monitor reported threat activity, examine historical trends and track intelligence developments through a centralised dashboard.

## Key features

- **Ransomware intelligence** — Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence** — Track reported device infections, credential exposure and malware family trends.
- **Historical analysis** — Explore intelligence across different reporting periods.
- **Change tracking** — Identify new and amended intelligence records.
- **Source monitoring** — Track intelligence provenance, retrieval status and source health.
- **Data export** — Export collected intelligence for further analysis.
- **Secure by default** — HTTPS, local-only network binding and secure API key management.
- **Local-first deployment** — Local database storage with automatic pre-upgrade backups.

## Intelligence sources

| Source | Intelligence |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Infostealer activity and credential exposure |

Intel360 is independent of and not affiliated with these intelligence providers.

## System requirements

- Ubuntu or a compatible Debian-based Linux distribution.
- Internet connectivity.
- Sudo privileges for dependency installation.
- A modern web browser.

Ubuntu 24.04 LTS with 2 CPU cores, 4 GB RAM and 2 GB of available storage is a suggested starting configuration rather than a formally benchmarked minimum.

Intel360 is built using Python, Streamlit and SQLite. Docker is not required.

## Installation

Download [setup-intel360-v0.1.3.3.sh](./setup-intel360-v0.1.3.3.sh) from this repository.

Open a terminal in the directory containing the downloaded installer:

```bash
cd ~/Downloads
bash setup-intel360-v0.1.3.3.sh
```

The installer automatically configures the required dependencies, Python virtual environment, locally trusted TLS certificates and application management scripts.

Once installation is complete, access Intel360 at:

**https://localhost:1360**

Port 1360 represents I360, reflecting the platform's identity.

An NVIDIA API key is not required for installation or core intelligence operations.

### Optional installation settings

HTTPS is enabled by default. Users who specifically require HTTP may opt out:

```bash
INTEL360_HTTPS=0 bash setup-intel360-v0.1.3.3.sh
```

To specify an alternative port:

```bash
INTEL360_PORT=8360 bash setup-intel360-v0.1.3.3.sh
```

Deployment preferences are retained across restarts and subsequent installations unless explicitly overridden.

## Security and privacy

Intel360 adopts a secure-by-default, local-first deployment model.

| Security control | Implementation |
|---|---|
| Transport encryption | HTTPS by default |
| Network binding | Localhost only (127.0.0.1) |
| Default port | 1360 |
| TLS certificates | Locally trusted certificates using mkcert |
| API key storage | Session-only by default |
| Persistent API credentials | Optional secure OS credential store |
| Intelligence storage | Local SQLite database |
| Usage telemetry | Disabled |
| Raw stolen credentials | Not collected |

Application-level authentication is not implemented in this release. Do not expose Intel360 directly to untrusted networks.

### HTTPS implementation

Intel360 uses mkcert to generate locally trusted TLS certificates for `localhost`, `127.0.0.1` and `::1`.

Certificates are stored in:

```text
~/intel360/tls/cert.pem
~/intel360/tls/key.pem
```

The installer validates existing certificates and renews them when required, including when they are approaching expiry. Certificate validation and renewal take place during installation or upgrade.

If HTTPS configuration fails, the installer reports an error rather than silently reverting to HTTP.

If your browser displays a certificate trust warning, run:

```bash
mkcert -install
```

Restart the browser before reconnecting.

The generated certificates are intended for local use. Protect both the application TLS private key and the local certificate authority's private key.

### NVIDIA API key management

Intel360 includes an experimental, optional NVIDIA-powered intelligence briefing feature.

Users may
