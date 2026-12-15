# Intel360 by Commandrine

**Local focus. Global intelligence.**

Intel360 is a free, locally hosted cyber threat intelligence dashboard focused on Singapore. It consolidates publicly available ransomware and infostealer intelligence into an accessible platform for cybersecurity practitioners, researchers and individuals.

**Current release:** v0.1.3.10 — Release Candidate

## Features

- **Overview** — Annual threat statistics and historical trends.
- **Ransomware** — Public victim claims, threat actors and monthly activity.
- **Infostealers** — Infected device observations, account exposure and malware family statistics.
- **Organisation Search** — Search locally retained intelligence for organisations of interest.
- **Data Management** — Update intelligence, manage historical records, create backups and restore data.
- **Contextual Help** — Integrated guidance throughout the application.

## Intelligence Sources

| Source | Intelligence |
|---|---|
| [Ransomware.live](https://www.ransomware.live/) | Public ransomware and extortion claims |
| [Dark Radar](https://darkradar.com/) | Singapore infostealer intelligence |

Automatic infostealer data collection currently covers 2025 onwards, subject to source availability.

## Requirements

- Ubuntu or compatible Debian-based Linux distribution
- Internet connection
- Web browser
- Administrator privileges for installing dependencies

No account, paid subscription or AI API key is required.

## Installation

Download the latest installer from this repository and run:

```bash
bash setup-intel360-v0.1.3.10-sidebar-fix.sh
```

The installer configures the required dependencies and creates the application directory at `~/intel360`.

Access Intel360 at:

**https://localhost:1360**

If your browser displays a certificate trust warning, ensure the local certificate authority has been installed and trusted:

```bash
mkcert -install
```

## Application Controls

| Action | Command |
|---|---|
| Start | `~/intel360/start.sh` |
| Stop | `~/intel360/stop.sh` |
| Restart | `~/intel360/restart.sh` |
| Check status | `~/intel360/status.sh` |

## Getting Started

Intel360 retrieves current-year intelligence when launched. Historical data can be downloaded through **Data Management**.

Select a reporting year from the sidebar to explore available intelligence. Expand **How to use this page** for guidance on interpreting statistics and using each workspace.

Filtered intelligence records can be exported for further analysis.

## Data Management

- **Update intelligence** — Retrieve current and historical intelligence.
- **Manage stored data** — Delete selected historical records or allow previously deleted data to be retrieved again.
- **Backup & Restore** — Create, verify, protect, download and restore database backups.
- **Sources & Data Quality** — Review source availability, reporting coverage and collection results.

## Privacy and Security

Intel360 is designed around a local-first architecture.

- Local SQLite database
- HTTPS enabled by default
- Localhost-only access by default
- No mandatory external account or AI service
- No collection of raw stolen passwords, session cookies or authentication tokens
- Configurable backup retention and protected backups

Internet access is required to retrieve intelligence from external sources.

## Upgrading

Stop Intel360 and run the latest installer:

```bash
~/intel360/stop.sh
bash setup-intel360-v0.1.3.10-sidebar-fix.sh
```

Existing intelligence data, backups and deployment preferences are retained. Download an important database backup before upgrading.

## Troubleshooting

Check the application status:

```bash
~/intel360/status.sh
```

View application logs:

```bash
tail -n 50 ~/intel360/intel360.log
```

Additional guidance is available under **About Intel360**.

## Disclaimer

Intel360 aggregates publicly available intelligence for informational and research purposes.

Ransomware claims are not independently confirmed incidents. Infostealer observations may contain duplicates, and reporting coverage depends on source availability. Missing records do not establish the absence of cyber threats.

Intel360 is not a substitute for professional security monitoring, incident response or independent verification.

---

Developed by [Commandrine](https://commandrine.lovable.app/).

*Making cybersecurity intelligence more accessible.*
