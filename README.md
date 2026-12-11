# Intel360

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.2 — Stable OSINT Baseline**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor reported threats, examine historical trends and track changes in threat activity through a centralised dashboard.

## Key features

- **Ransomware intelligence:** Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence:** Track reported device infections, credential exposure and malware family trends.
- **Historical analysis:** Explore intelligence across different reporting periods.
- **Change tracking:** Identify newly discovered, amended and restored intelligence records.
- **Data provenance:** Maintain visibility of intelligence sources and retrieval status.
- **Source health monitoring:** Monitor intelligence retrieval outcomes.
- **Data export:** Export intelligence for further analysis and reporting.
- **Local-first architecture:** Retain control of collected intelligence through local database storage.
- **HTTPS support:** Secure local browser-to-application communications.
- **Database preservation:** Automatically back up existing intelligence databases before upgrades.
- **Modular architecture:** Provide a foundation for future intelligence source integrations.

## Intelligence sources

| Source | Intelligence category |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Infostealer activity and credential exposure observations |

Intel360 is an independent platform and is not affiliated with these intelligence providers.

## Technology stack

- Python
- Streamlit
- SQLite
- Pandas
- Requests
- Beautiful Soup
- mkcert (optional HTTPS implementation)

## System requirements

Intel360 is designed for Ubuntu and compatible Debian-based Linux environments.

Recommended starting configuration:

| Component | Recommendation |
|---|---|
| Operating system | Ubuntu 24.04 LTS |
| Processor | 2 virtual CPU cores |
| Memory | 4 GB RAM |
| Available storage | 2 GB |
| Network | Internet connectivity |
| Browser | Firefox, Chrome or Chromium |
| Permissions | Sudo access for dependency installation |

These are suggested starting specifications rather than formally benchmarked minimum requirements.

Intel360 can be installed on a physical Linux workstation or within a Linux virtual machine.

Docker is not required.

## Installation

Download `setup-intel360-v0.1.3.2.sh` from this repository.

Open a terminal and navigate to the directory containing the downloaded installer.

For example:

```bash
cd ~/Downloads
```

### Option A — HTTPS installation (recommended)

Run:

```bash
INTEL360_HTTPS=1 bash setup-intel360-v0.1.3.2.sh
```

The installer will:

1. Check for required Python components.
2. Install missing supported system dependencies.
3. Create a dedicated Python virtual environment.
4. Install the required Python packages.
5. Install mkcert and certificate management dependencies if required.
6. Establish a locally trusted certificate authority.
7. Generate a local TLS certificate and private key.
8. Configure Intel360 to use HTTPS.
9. Create application management scripts.
10. Launch Intel360.

Once installation is complete, access Intel360 at:

```text
https://localhost:8501
```

### Option B — HTTP installation

For local testing without HTTPS, run:

```bash
bash setup-intel360-v0.1.3.2.sh
```

Access Intel360 at:

```text
http://localhost:8501
```

This assumes no existing TLS certificates are present in the installation directory.

HTTPS is recommended for routine use.

# Intel360 by Commandrine

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.2 — Stable OSINT Baseline**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor reported threats, examine historical trends and track changes in threat activity through a centralised dashboard.

## Key features

- **Ransomware intelligence:** Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence:** Track reported device infections, credential exposure and malware family trends.
- **Historical analysis:** Explore intelligence across different reporting periods.
- **Change tracking:** Identify newly discovered, amended and restored intelligence records.
- **Data provenance:** Maintain visibility of intelligence sources and retrieval status.
- **Source health monitoring:** Monitor intelligence retrieval outcomes.
- **Data export:** Export intelligence for further analysis and reporting.
- **Local-first architecture:** Retain control of collected intelligence through local database storage.
- **HTTPS support:** Secure local browser-to-application communications.
- **Database preservation:** Automatically back up existing intelligence databases before upgrades.
- **Modular architecture:** Provide a foundation for future intelligence source integrations.

## Intelligence sources

| Source | Intelligence category |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Infostealer activity and credential exposure observations |

Intel360 is an independent platform and is not affiliated with these intelligence providers.

## Technology stack

- Python
- Streamlit
- SQLite
- Pandas
- Requests
- Beautiful Soup
- mkcert (optional HTTPS implementation)

## System requirements

Intel360 is designed for Ubuntu and compatible Debian-based Linux environments.

Recommended starting configuration:

| Component | Recommendation |
|---|---|
| Operating system | Ubuntu 24.04 LTS |
| Processor | 2 virtual CPU cores |
| Memory | 4 GB RAM |
| Available storage | 2 GB |
| Network | Internet connectivity |
| Browser | Firefox, Chrome or Chromium |
| Permissions | Sudo access for dependency installation |

These are suggested starting specifications rather than formally benchmarked minimum requirements.

Intel360 can be installed on a physical Linux workstation or within a Linux virtual machine.

Docker is not required.

## Installation

Download `setup-intel360-v0.1.3.2.sh` from this repository.

Open a terminal and navigate to the directory containing the downloaded installer.

For example:

```bash
cd ~/Downloads
```

### Option A — HTTPS installation (recommended)

Run:

```bash
INTEL360_HTTPS=1 bash setup-intel360-v0.1.3.2.sh
```

The installer will:

1. Check for required Python components.
2. Install missing supported system dependencies.
3. Create a dedicated Python virtual environment.
4. Install the required Python packages.
5. Install mkcert and certificate management dependencies if required.
6. Establish a locally trusted certificate authority.
7. Generate a local TLS certificate and private key.
8. Configure Intel360 to use HTTPS.
9. Create application management scripts.
10. Launch Intel360.

Once installation is complete, access Intel360 at:

```text
https://localhost:8501
```

### Option B — HTTP installation

For local testing without HTTPS, run:

```bash
bash setup-intel360-v0.1.3.2.sh
```

Access Intel360 at:

```text
http://localhost:8501
```

This assumes no existing TLS certificates are present in the installation directory.

HTTPS is recommended for routine use.

## HTTPS implementation

Intel360 uses mkcert to generate locally trusted TLS certificates without requiring a public domain name or an external certificate provider.

The generated certificate supports:

- localhost
- 127.0.0.1
- ::1

Certificates are stored in:

```text
~/intel360/tls/cert.pem
~/intel360/tls/key.pem
```

The private key is restricted to the owning user.

Intel360 automatically detects the certificate and private key during startup and enables HTTPS when both files are present.

### Enabling HTTPS on an existing installation

Stop Intel360:

```bash
~/intel360/stop.sh
```

Navigate to the installer directory and rerun the installer with HTTPS enabled:

```bash
cd ~/Downloads
INTEL360_HTTPS=1 bash setup-intel360-v0.1.3.2.sh
```

The installer preserves the existing intelligence database and creates a backup before updating the application.

### Certificate trust

If your browser displays a certificate warning, ensure that the local certificate authority has been installed:

```bash
mkcert -install
```

Restart the browser and try again.

Do not routinely bypass certificate warnings.

The certificates are intended for local development and self-hosted use. They are not publicly trusted certificates suitable for unrestricted internet-facing deployment.

## Application management

The default installation directory is:

```text
~/intel360/
```

### Start Intel360

```bash
~/intel360/start.sh
```

### Stop Intel360

```bash
~/intel360/stop.sh
```

### Restart Intel360

```bash
~/intel360/restart.sh
```

### Check application status

```bash
~/intel360/status.sh
```

The installer also creates Intel360 Start and Intel360 Stop shortcuts for compatible Linux desktop environments.

## Intelligence synchronisation

Intel360 initiates intelligence synchronisation when a new application process starts and the dashboard is opened.

Users may also manually refresh intelligence through the dashboard.

The platform does not continuously poll external intelligence sources.

Synchronisation progress is displayed through the dashboard, and retrieved intelligence is retained in the local database.

Where an existing ransomware claim is no longer returned by its source, Intel360 may mark it as pending verification rather than automatically assuming that the claim has been withdrawn or deleted.

## Database management

Intel360 uses SQLite to store collected intelligence locally.

The database is located at:

```text
~/intel360/intelligence.db
```

### Automatic backups

When the installer is rerun against an existing installation, a timestamped database backup is created automatically.

Backup filenames follow this format:

```text
intelligence-backup-YYYYMMDD-HHMMSS-microseconds.db
```

List existing backups:

```bash
ls -lht ~/intel360/intelligence-backup-*.db
```

### Manual database backup

The following command creates a consistent SQLite backup without requiring Intel360 to be stopped:

```bash
python3 - <<'PY'
import sqlite3
from pathlib import Path
from datetime import datetime

root = Path.home() / "intel360"
source = root / "intelligence.db"

if not source.is_file():
    raise SystemExit("Intel360 database not found.")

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

Users are encouraged to retain additional database backups outside the host machine or virtual machine.

Database backups do not include application code, TLS certificates or local certificate authority private keys.

## Upgrading Intel360

Before installing a newer release:

1. Download the new release installer.
2. Create an independent database backup.
3. Stop the existing Intel360 instance.
4. Run the new installer.
5. Verify that historical intelligence remains accessible.

For an HTTPS-enabled installation:

```bash
~/intel360/stop.sh
cd ~/Downloads
INTEL360_HTTPS=1 bash setup-intel360-NEW-VERSION.sh
```

Replace `NEW-VERSION` with the actual release version.

Always review release-specific upgrade instructions before proceeding.

Downgrading to an earlier release is not guaranteed to be database-compatible.

## Application logs

Intel360 stores application logs at:

```text
~/intel360/intel360.log
```

View recent log entries:

```bash
tail -n 100 ~/intel360/intel360.log
```

Monitor logs continuously:

```bash
tail -f ~/intel360/intel360.log
```

Press Ctrl+C to exit continuous log monitoring.

## Troubleshooting

### Intel360 does not start

Check the application status and logs:

```bash
~/intel360/status.sh
tail -n 100 ~/intel360/intel360.log
```

### Port 8501 is already occupied

Check whether another application is using the port:

```bash
ss -ltnp 'sport = :8501'
```

Stop the conflicting application before restarting Intel360.

### Browser does not open automatically

Open the appropriate address manually:

```text
https://localhost:8501
```

Or, for an HTTP-only installation:

```text
http://localhost:8501
```

### Intelligence retrieval fails

Check:

- Internet connectivity.
- DNS resolution.
- External intelligence source availability.
- Outbound firewall restrictions.
- Source health information within Intel360.
- Application logs.

External intelligence sources may experience outages, change their interfaces or impose access restrictions.

### Intel360 does not stop immediately

Intel360 attempts to cancel active synchronisation before terminating its application process.

If synchronisation is still running, allow cancellation to complete and retry the stop command.

## Security and privacy

Intel360 adopts a local-first deployment model.

- The application binds to the local loopback interface.
- The default deployment does not expose the dashboard to the local network or internet.
- Intelligence records are stored in a local SQLite database.
- HTTPS is supported for local browser communications.
- Raw stolen credentials are not collected.
- Streamlit usage statistics are disabled.
- Core intelligence collection does not require an AI service.

HTTPS provides transport encryption but does not replace authentication, access control or operating system security.

The default deployment does not implement application-level user authentication. Do not expose Intel360 directly to untrusted networks.

Users should keep their operating system and application dependencies updated.

### Optional AI briefing

Version 0.1.3.2 includes an experimental, optional NVIDIA-powered intelligence briefing feature.

This feature is not required for intelligence collection, monitoring or historical analysis.

When explicitly invoked, selected aggregate statistics are transmitted to NVIDIA for processing. Victim names and raw credentials are not included in the briefing request.

The NVIDIA API key is session-based and is not required for normal OSINT operations.

The optional briefing feature should not be considered a validated intelligence assessment engine.

## Intelligence limitations

Intel360 aggregates publicly available intelligence and does not independently verify every reported event.

Users should consider the following limitations:

- Ransomware claims do not necessarily represent confirmed cybersecurity incidents.
- Multiple claims may relate to the same organisation.
- Infostealer observations may include repeated devices or accounts.
- Missing observations do not necessarily indicate an absence of threat activity.
- Source coverage and reporting methodologies may change over time.
- Singapore attribution is based on the intelligence providers' classifications.
- Relationships between different intelligence categories do not establish causation.

Intel360 supports intelligence analysis and cybersecurity awareness rather than replacing independent verification or professional judgement.

## Design philosophy

Intel360 is built around five principles:

- **Accessibility:** Make publicly available cyber threat intelligence easier to understand and analyse.
- **Transparency:** Preserve intelligence provenance and acknowledge source limitations.
- **Data sovereignty:** Maintain local control of collected intelligence.
- **Simplicity:** Minimise deployment complexity and external dependencies.
- **Extensibility:** Enable future intelligence source and analytical capability integrations.

## Roadmap

Potential future enhancements include:

- Additional intelligence source integrations.
- Enhanced historical and year-on-year analysis.
- Improved intelligence quality assessment.
- AI-assisted intelligence interpretation.
- Enhanced database management.
- Configurable intelligence notifications.
- Additional deployment options.

These are planned or exploratory capabilities and are not necessarily available in the current release.

## Responsible use

Intel360 is intended for legitimate cybersecurity research, defensive intelligence analysis, education and situational awareness.

Users are responsible for complying with applicable laws, data protection obligations and the terms of use of external intelligence providers.

## About Commandrine

Intel360 is developed under Commandrine, an initiative focused on making cybersecurity knowledge, tools and intelligence more accessible.

[Visit Commandrine](https://commandrine.lovable.app)

---

**Intel360 by Commandrine**

*Local focus. Global intelligence.*nerate locally trusted TLS certificates without requiring a public domain name or an external certificate provider.

The generated certificate supports:

- localhost
- 127.0.0.1
- ::1

Certificates are stored in:

```text
~/intel360/tls/cert.pem
~/intel360/tls/key.pem
```

The private key is restricted to the owning user.

Intel360 automatically detects the certificate and private key during startup and enables HTTPS when both files are present.

### Enabling HTTPS on an existing installation

Stop Intel360:

```bash
~/intel360/stop.sh
```

Navigate to the installer directory and rerun the installer with HTTPS enabled:

```bash
cd ~/Downloads
INTEL360_HTTPS=1 bash setup-intel360-v0.1.3.2.sh
```

The installer preserves the existing intelligence database and creates a backup before updating the application.

### Certificate trust

If your browser displays a certificate warning, ensure that the local certificate authority has been installed:

```bash
mkcert -install
```

Restart the browser and try again.

Do not routinely bypass certificate warnings.

The certificates are intended for local development and self-hosted use. They are not publicly trusted certificates suitable for unrestricted internet-facing deployment.

## Application management

The default installation directory is:

```text
~/intel360/
```

### Start Intel360

```bash
~/intel360/start.sh
```

### Stop Intel360

```bash
~/intel360/stop.sh
```

### Restart Intel360

```bash
~/intel360/restart.sh
```

### Check application status

```bash
~/intel360/status.sh
```

The installer also creates Intel360 Start and Intel360 Stop shortcuts for compatible Linux desktop environments.

## Intelligence synchronisation

Intel360 initiates intelligence synchronisation when a new application process starts and the dashboard is opened.

Users may also manually refresh intelligence through the dashboard.

The platform does not continuously poll external intelligence sources.

Synchronisation progress is displayed through the dashboard, and retrieved intelligence is retained in the local database.

Where an existing ransomware claim is no longer returned by its source, Intel360 may mark it as pending verification rather than automatically assuming that the claim has been withdrawn or deleted.

## Database management

Intel360 uses SQLite to store collected intelligence locally.

The database is located at:

```text
~/intel360/intelligence.db
```

### Automatic backups

When the installer is rerun against an existing installation, a timestamped database backup is created automatically.

Backup filenames follow this format:

```text
intelligence-backup-YYYYMMDD-HHMMSS-microseconds.db
```

List existing backups:

```bash
ls -lht ~/intel360/intelligence-backup-*.db
```

### Manual database backup

The following command creates a consistent SQLite backup without requiring Intel360 to be stopped:

```bash
python3 - <<'PY'
import sqlite3
from pathlib import Path
from datetime import datetime

root = Path.home() / "intel360"
source = root / "intelligence.db"

if not source.is_file():
    raise SystemExit("Intel360 database not found.")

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

Users are encouraged to retain additional database backups outside the host machine or virtual machine.

Database backups do not include application code, TLS certificates or local certificate authority private keys.

## Upgrading Intel360

Before installing a newer release:

1. Download the new release installer.
2. Create an independent database backup.
3. Stop the existing Intel360 instance.
4. Run the new installer.
5. Verify that historical intelligence remains accessible.

For an HTTPS-enabled installation:

```bash
~/intel360/stop.sh
cd ~/Downloads
INTEL360_HTTPS=1 bash setup-intel360-NEW-VERSION.sh
```

Replace `NEW-VERSION` with the actual release version.

Always review release-specific upgrade instructions before proceeding.

Downgrading to an earlier release is not guaranteed to be database-compatible.

## Application logs

Intel360 stores application logs at:

```text
~/intel360/intel360.log
```

View recent log entries:

```bash
tail -n 100 ~/intel360/intel360.log
```

Monitor logs continuously:

```bash
tail -f ~/intel360/intel360.log
```

Press Ctrl+C to exit continuous log monitoring.

## Troubleshooting

### Intel360 does not start

Check the application status and logs:

```bash
~/intel360/status.sh
tail -n 100 ~/intel360/intel360.log
```

### Port 8501 is already occupied

Check whether another application is using the port:

```bash
ss -ltnp 'sport = :8501'
```

Stop the conflicting application before restarting Intel360.

### Browser does not open automatically

Open the appropriate address manually:

```text
https://localhost:8501
```

Or, for an HTTP-only installation:

```text
http://localhost:8501
```

### Intelligence retrieval fails

Check:

- Internet connectivity.
- DNS resolution.
- External intelligence source availability.
- Outbound firewall restrictions.
- Source health information within Intel360.
- Application logs.

External intelligence sources may experience outages, change their interfaces or impose access restrictions.

### Intel360 does not stop immediately

Intel360 attempts to cancel active synchronisation before terminating its application process.

If synchronisation is still running, allow cancellation to complete and retry the stop command.

## Security and privacy

Intel360 adopts a local-first deployment model.

- The application binds to the local loopback interface.
- The default deployment does not expose the dashboard to the local network or internet.
- Intelligence records are stored in a local SQLite database.
- HTTPS is supported for local browser communications.
- Raw stolen credentials are not collected.
- Streamlit usage statistics are disabled.
- Core intelligence collection does not require an AI service.

HTTPS provides transport encryption but does not replace authentication, access control or operating system security.

The default deployment does not implement application-level user authentication. Do not expose Intel360 directly to untrusted networks.

Users should keep their operating system and application dependencies updated.

### Optional AI briefing

Version 0.1.3.2 includes an experimental, optional NVIDIA-powered intelligence briefing feature.

This feature is not required for intelligence collection, monitoring or historical analysis.

When explicitly invoked, selected aggregate statistics are transmitted to NVIDIA for processing. Victim names and raw credentials are not included in the briefing request.

The NVIDIA API key is session-based and is not required for normal OSINT operations.

The optional briefing feature should not be considered a validated intelligence assessment engine.

## Intelligence limitations

Intel360 aggregates publicly available intelligence and does not independently verify every reported event.

Users should consider the following limitations:

- Ransomware claims do not necessarily represent confirmed cybersecurity incidents.
- Multiple claims may relate to the same organisation.
- Infostealer observations may include repeated devices or accounts.
- Missing observations do not necessarily indicate an absence of threat activity.
- Source coverage and reporting methodologies may change over time.
- Singapore attribution is based on the intelligence providers' classifications.
- Relationships between different intelligence categories do not establish causation.

Intel360 supports intelligence analysis and cybersecurity awareness rather than replacing independent verification or professional judgement.

## Design philosophy

Intel360 is built around five principles:

- **Accessibility:** Make publicly available cyber threat intelligence easier to understand and analyse.
- **Transparency:** Preserve intelligence provenance and acknowledge source limitations.
- **Data sovereignty:** Maintain local control of collected intelligence.
- **Simplicity:** Minimise deployment complexity and external dependencies.
- **Extensibility:** Enable future intelligence source and analytical capability integrations.

## Roadmap

Potential future enhancements include:

- Additional intelligence source integrations.
- Enhanced historical and year-on-year analysis.
- Improved intelligence quality assessment.
- AI-assisted intelligence interpretation.
- Enhanced database management.
- Configurable intelligence notifications.
- Additional deployment options.

These are planned or exploratory capabilities and are not necessarily available in the current release.

## Responsible use

Intel360 is intended for legitimate cybersecurity research, defensive intelligence analysis, education and situational awareness.

Users are responsible for complying with applicable laws, data protection obligations and the terms of use of external intelligence providers.

## About Commandrine

Intel360 is developed under Commandrine, an initiative focused on making cybersecurity knowledge, tools and intelligence more accessible.

[Visit Commandrine](https://commandrine.lovable.app)

---

**Intel360 by Commandrine**

*Local focus. Global intelligence.*# Intel360

### A Singapore-focused cyber threat intelligence observatory

*Local focus. Global intelligence.*

**Current release: v0.1.3.2 — Stable OSINT Baseline**

## Overview

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor reported threats, examine historical trends and track changes in threat activity through a centralised dashboard.

## Key features

- **Ransomware intelligence:** Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence:** Track reported device infections, credential exposure and malware family trends.
- **Historical analysis:** Explore intelligence across different reporting periods.
- **Change tracking:** Identify newly discovered, amended and restored intelligence records.
- **Data provenance:** Maintain visibility of intelligence sources and retrieval status.
- **Source health monitoring:** Monitor intelligence retrieval outcomes.
- **Data export:** Export intelligence for further analysis and reporting.
- **Local-first architecture:** Retain control of collected intelligence through local database storage.
- **HTTPS support:** Secure local browser-to-application communications.
- **Database preservation:** Automatically back up existing intelligence databases before upgrades.
- **Modular architecture:** Provide a foundation for future intelligence source integrations.

## Intelligence sources

| Source | Intelligence category |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Infostealer activity and credential exposure observations |

Intel360 is an independent platform and is not affiliated with these intelligence providers.

## Technology stack

- Python
- Streamlit
- SQLite
- Pandas
- Requests
- Beautiful Soup
- mkcert (optional HTTPS implementation)

## System requirements

Intel360 is designed for Ubuntu and compatible Debian-based Linux environments.

Recommended starting configuration:

| Component | Recommendation |
|---|---|
| Operating system | Ubuntu 24.04 LTS |
| Processor | 2 virtual CPU# Intel360

**A Singapore-focused cyber threat intelligence observatory.**

Intel360 is a lightweight, self-hosted cyber threat intelligence platform designed to provide visibility into Singapore's evolving cyber threat landscape through the collection, consolidation and visualisation of publicly available threat intelligence.

The platform brings together intelligence from multiple open-source intelligence (OSINT) sources, enabling cybersecurity professionals, researchers and organisations to monitor emerging threats, examine historical trends and track changes in reported threat activity through a centralised dashboard.

### Key features

- **Ransomware intelligence** — Monitor publicly reported ransomware and extortion claims associated with Singapore.
- **Infostealer intelligence** — Track reported device infections, credential exposure and malware family trends.
- **Historical analysis** — Explore intelligence across different reporting periods.
- **Change tracking** — Identify newly discovered and amended intelligence records.
- **Data provenance** — Maintain visibility of intelligence sources and retrieval status.
- **Data export** — Export intelligence for further analysis and reporting.
- **Local-first architecture** — Retain control of collected intelligence through local database storage.
- **Modular architecture** — Support future integration of additional intelligence sources.

### Intelligence sources

- Ransomware.live
- Dark Radar

### Technology stack

- Python
- Streamlit
- SQLite

### Design philosophy

Intel360 is built around transparency, simplicity, data sovereignty and extensibility. It seeks to make publicly available cyber threat intelligence more accessible, structured and useful without requiring expensive commercial intelligence subscriptions.

### Intelligence limitations

Intel360 aggregates publicly available intelligence. Reported ransomware claims do not necessarily represent confirmed cybersecurity incidents, and infostealer observations may not represent unique victims.

The platform is intended to support cybersecurity awareness, research and intelligence analysis rather than replace independent verification or professional judgement.

### Current release

**v0.1.3.2 — Stable OSINT baseline**

Core intelligence collection, monitoring and historical analysis operate independently of AI services.
