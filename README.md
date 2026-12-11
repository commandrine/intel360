# Intel360 by Commandrine

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.2 — Stable OSINT Baseline**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

It enables cybersecurity professionals, researchers and organisations to monitor reported threat activity, examine historical trends and track intelligence developments through a centralised dashboard.

## Key features

- **Ransomware intelligence** — Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence** — Track reported device infections, credential exposure and malware family trends.
- **Historical analysis** — Explore and compare intelligence across reporting periods.
- **Change tracking** — Identify new and amended intelligence records.
- **Source monitoring** — Track intelligence provenance, retrieval status and source health.
- **Data export** — Export collected intelligence for further analysis.
- **Local-first deployment** — Maintain intelligence in a local database with HTTPS support and automatic pre-upgrade backups.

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

Ubuntu 24.04 LTS with 2 CPU cores, 4 GB RAM and 2 GB of available storage is a suggested starting configuration, not a formally benchmarked minimum.

Intel360 is built using Python, Streamlit and SQLite. Docker is not required.

## Installation

Download `setup-intel360-v0.1.3.2.sh` from this repository and open a terminal in the directory containing the installer.

For example:

```bash
cd ~/Downloads
```

### HTTPS installation (recommended)

```bash
INTEL360_HTTPS=1 bash setup-intel360-v0.1.3.2.sh
```

Access Intel360 at:

**https://localhost:8501**

The installer automatically installs the required dependencies, creates a Python virtual environment, configures locally trusted TLS certificates using mkcert and launches Intel360.

### HTTP installation

For local testing without HTTPS:

```bash
bash setup-intel360-v0.1.3.2.sh
```

Access Intel360 at:

**http://localhost:8501**

HTTP is used when no existing TLS certificates are present.

## HTTPS configuration

Intel360 uses mkcert to generate locally trusted TLS certificates for `localhost`, `127.0.0.1` and `::1`.

Certificates are stored in:

```text
~/intel360/tls/cert.pem
~/intel360/tls/key.pem
```

HTTPS is automatically enabled when both files are present.

To enable HTTPS on an existing installation, stop Intel360 and rerun the installer with `INTEL360_HTTPS=1`.

If the browser displays a certificate trust warning, run:

```bash
mkcert -install
```

Restart the browser before reconnecting.

These certificates are intended for local use and are not publicly trusted certificates for internet-facing deployments.

## Application management

Intel360 is installed in `~/intel360/`.

| Action | Command |
|---|---|
| Start | `~/intel360/start.sh` |
| Stop | `~/intel360/stop.sh` |
| Restart | `~/intel360/restart.sh` |
| Check status | `~/intel360/status.sh` |
| View logs | `tail -n 100 ~/intel360/intel360.log` |

Desktop shortcuts are also provided for compatible Linux desktop environments.

## Intelligence synchronisation

Intel360 retrieves intelligence when the application starts and the dashboard is opened. Users can also initiate synchronisation manually.

Synchronisation progress and source retrieval status are displayed within the dashboard.

Intel360 does not continuously poll external intelligence sources. Previously collected ransomware claims that are no longer returned by a source may be marked as pending verification rather than automatically deleted.

## Database backup and upgrades

Intelligence is stored locally in:

```text
~/intel360/intelligence.db
```

The installer automatically creates a timestamped database backup before updating an existing installation.

List available backups:

```bash
ls -lht ~/intel360/intelligence-backup-*.db
```

### Manual backup

Create a consistent database backup without stopping Intel360:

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
    print(dst.execute("PRAGMA integrity_check").fetchone()[0])

print("Backup created:", backup)
PY
```

Keep additional backups outside the host machine or virtual machine.

### Upgrading

Back up the database, stop Intel360 and run the newer release installer.

For HTTPS installations:

```bash
~/intel360/stop.sh
INTEL360_HTTPS=1 bash setup-intel360-NEW-VERSION.sh
```

Replace `NEW-VERSION` with the downloaded release version.

Always review release-specific upgrade instructions. Database compatibility when downgrading is not guaranteed.

## Security and privacy

- Intel360 binds to the local loopback interface by default.
- Intelligence is stored locally.
- Raw stolen credentials are not collected.
- Streamlit usage statistics are disabled.
- HTTPS encrypts local browser-to-application communications.
- Core OSINT functionality operates independently of AI services.

Application-level authentication is not implemented in this release. Do not expose Intel360 directly to untrusted networks.

### Optional AI briefing

Version 0.1.3.2 includes an experimental NVIDIA-powered briefing feature. When explicitly invoked, selected aggregate statistics are transmitted to NVIDIA for processing.

The API key is session-based. The feature is optional and is not required for normal intelligence collection or analysis.

## Troubleshooting

| Issue | Recommended action |
|---|---|
| Application fails to start | Check application status and logs. |
| Port 8501 is occupied | Run `ss -ltnp 'sport = :8501'` to identify the conflicting application. |
| Browser does not open | Navigate manually to the appropriate localhost address. |
| HTTPS certificate warning | Run `mkcert -install` and restart the browser. |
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

## Roadmap

- Additional intelligence sources.
- Enhanced historical and year-on-year analysis.
- Intelligence quality assessment.
- AI-assisted intelligence interpretation.
- Enhanced database management.
- Configurable intelligence notifications.

## About Commandrine

Intel360 is developed under Commandrine, an initiative focused on making cybersecurity knowledge, tools and intelligence more accessible.

[Visit Commandrine](https://commandrine.lovable.app)

---

**Intel360 by Commandrine — Local focus. Global intelligence.**
