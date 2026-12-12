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

Users may choose between:

- **Session-only storage (default):** Enter the API key through a masked input field. The application does not intentionally persist the key.
- **Secure persistent storage (optional):** Explicitly save the key using GNOME Keyring or another compatible Linux Secret Service credential store.

If secure credential storage is unavailable, session-only operation remains available. Intel360 does not fall back to plaintext credential files.

Users can clear their current session key or remove a previously saved credential.

When the briefing feature is explicitly invoked, selected aggregate statistics are transmitted to NVIDIA for processing. Victim names and raw credentials are not included in the briefing request.

Core OSINT functionality operates independently of AI services.

## Application management

The default installation directory is `~/intel360/`.

| Action | Command |
|---|---|
| Start | `~/intel360/start.sh` |
| Stop | `~/intel360/stop.sh` |
| Restart | `~/intel360/restart.sh` |
| Check status | `~/intel360/status.sh` |
| View logs | `tail -n 100 ~/intel360/intel360.log` |

Desktop shortcuts are provided for compatible Linux desktop environments.

## Intelligence synchronisation

Intel360 retrieves intelligence when the application starts and the dashboard is opened. Users may also initiate synchronisation manually.

Synchronisation progress and source retrieval status are displayed within the dashboard.

The platform does not continuously poll external intelligence sources. Previously collected ransomware claims that are no longer returned by a source may be marked as pending verification rather than automatically deleted.

## Database backup and upgrades

Intelligence is stored locally in:

```text
~/intel360/intelligence.db
```

The installer automatically creates a timestamped SQLite database backup before updating an existing installation.

List available backups:

```bash
ls -lht ~/intel360/intelligence-backup-*.db
```

### Manual backup

Create a consistent SQLite database backup without stopping Intel360:

```bash
python3 - <<'PY'
import sqlite3
from pathlib import Path
from datetime import datetime

root = Path.home() / "intel360"
source = root / "intelligence.db"

if not source.is_file():
    raise SystemExit("Database not found.")

stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
backup = root / f"intelligence-backup-{stamp}.db"

with sqlite3.connect(
    source.as_uri() + "?mode=ro", uri=True
) as src, sqlite3.connect(backup) as dst:
    src.backup(dst)
    result = dst.execute(
        "PRAGMA integrity_check"
    ).fetchone()[0]

print("Backup created:", backup)
print("Integrity check:", result)
PY
```

Keep additional backups outside the host machine or virtual machine.

### Upgrading from v0.1.3.2

Create an independent database backup, download the new installer and run:

```bash
~/intel360/stop.sh
cd ~/Downloads
bash setup-intel360-v0.1.3.3.sh
```

The upgrade preserves the existing intelligence database and introduces the new deployment defaults.

The default application address changes from port 8501 to:

**https://localhost:1360**

Update any existing browser bookmarks accordingly.

Deployment preferences are stored in:

```text
~/intel360/deployment.json
```

Database compatibility when downgrading to an earlier release is not guaranteed.

## Troubleshooting

| Issue | Recommended action |
|---|---|
| Application fails to start | Check application status and logs. |
| Port 1360 is occupied | Run `ss -ltnp 'sport = :1360'` or configure an alternative port. |
| Browser does not open | Navigate manually to the configured localhost address. |
| HTTPS certificate warning | Run `mkcert -install` and restart the browser. |
| Secure credential store unavailable | Use session-only API key management. |
| Intelligence retrieval fails | Check connectivity, DNS, firewall restrictions and source health. |
| Application does not stop immediately | Allow active synchronisation cancellation to complete before retrying. |

## Intelligence limitations

Intel360 aggregates publicly available intelligence and does not independently verify every reported event.

- Ransomware claims are not necessarily confirmed incidents or unique affected organisations.
- Infostealer observations may include repeated devices or accounts.
- Missing observations do not establish an absence of threat activity.
- Source coverage, reporting methodologies and geographical attribution may vary.
- Relationships between intelligence categories do not establish causation.

Intel360 is intended for legitimate cybersecurity research, defensive intelligence analysis and situational awareness. Users are responsible for complying with applicable laws and intelligence providers' terms of use.

## Release history

### v0.1.3.3 — Secure by Default

- HTTPS enabled by default.
- Default application port changed from 8501 to 1360.
- Configurable port with conflict detection.
- Automatic TLS certificate validation and renewal during setup.
- Persistent deployment preferences.
- Optional secure NVIDIA API key storage.
- Session credential clearing and saved credential removal.
- Updated application management scripts.
- Existing OSINT functionality and database backup mechanisms retained.

### v0.1.3.2 — Stable OSINT Baseline

Established the baseline for intelligence collection, historical analysis, source monitoring and change tracking.

## Roadmap

- Additional intelligence source integrations.
- Enhanced historical and year-on-year analysis.
- Intelligence quality assessment.
- AI-assisted intelligence interpretation.
- Enhanced database management.
- Configurable intelligence notifications.

## About Commandrine

Intel360 is developed under Commandrine, an initiative focused on making cybersecurity knowledge, tools and intelligence more accessible.

[Visit Commandrine](https://commandrine.lovable.app)

---

**Intel360 by Commandrine**

*Local focus. Global intelligence.*
